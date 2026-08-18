# Disaster Recovery Runbook

## Targets

| Metric | Target | Mechanism |
|--------|--------|-----------|
| RTO (Recovery Time Objective) | < 60 seconds | Route 53 health check failover |
| RPO (Recovery Point Objective) | < 1 second | Aurora Global DB continuous replication |
| MTTR (Mean Time to Recovery) | < 5 minutes end-to-end | Automated + scripted restore |

## Failover Architecture

Route 53 monitors the primary ALB via HTTPS health checks every 30 seconds. After 3 consecutive failures (~90s detection window), Route 53 promotes the secondary record and DNS TTL expires within 60 seconds for most resolvers. The secondary ECS service is kept **warm** (minimum 1 task running) so it can receive traffic without cold-start delay.

## Automated Failover (Preferred Path)

No manual intervention required for standard region outages. The system automatically:

1. Route 53 detects primary health check failure
2. DNS resolves to secondary ALB
3. Secondary ECS service receives traffic
4. Aurora secondary (reader) handles read traffic; writes fail until Aurora failover

> **Note:** Aurora Global Database does **not** automatically promote the secondary cluster. If the primary Aurora cluster becomes unavailable, trigger a manual failover (Step 3 below).

## Manual Failover Procedure

### Option A: GitHub Actions (Recommended)

1. Go to **Actions → DR Failover**
2. Select `failover-to-secondary`
3. Type `CONFIRM` in the confirmation field
4. Run workflow

### Option B: CLI

```bash
export PRIMARY_REGION=us-east-1
export SECONDARY_REGION=us-west-2
export PROJECT=ecommerce
export API_DOMAIN=api.example.com
export GLOBAL_CLUSTER_IDENTIFIER=ecommerce-global

./chaos/simulate_outage.sh
```

### Manual Steps (when automation is unavailable)

**Step 1: Scale down primary ECS**
```bash
aws ecs update-service \
  --cluster ecommerce-primary \
  --service ecommerce-primary-app \
  --desired-count 0 \
  --region us-east-1
```

**Step 2: Promote Aurora secondary (if primary DB is down)**
```bash
aws rds failover-global-cluster \
  --global-cluster-identifier ecommerce-global \
  --target-db-cluster-identifier arn:aws:rds:us-west-2:<account>:cluster:ecommerce-secondary
```

> Aurora promotion takes 1–2 minutes. Update the secondary Secrets Manager secret with the new writer endpoint afterwards.

**Step 3: Update Secrets Manager in secondary region**
```bash
NEW_ENDPOINT=$(aws rds describe-db-clusters \
  --db-cluster-identifier ecommerce-secondary \
  --region us-west-2 \
  --query 'DBClusters[0].Endpoint' \
  --output text)

aws secretsmanager update-secret \
  --secret-id ecommerce/secondary/db/credentials \
  --secret-string "{\"host\":\"${NEW_ENDPOINT}\", ...}" \
  --region us-west-2
```

**Step 4: Force ECS task replacement to pick up new secret**
```bash
aws ecs update-service \
  --cluster ecommerce-secondary \
  --service ecommerce-secondary-app \
  --force-new-deployment \
  --region us-west-2
```

## Verification

After failover (automated or manual), run:

```bash
./chaos/verify_failover.sh
```

Expected output: all 6 checks pass.

## Restoring Primary Region

After the primary region is back online:

```bash
./chaos/restore-primary.sh
```

Or via GitHub Actions → **DR Failover** → `restore-primary`.

The script:
1. Restores ECS service desired count
2. Waits for primary ALB to become healthy
3. Re-enables Route 53 health check
4. Waits for DNS to shift back to primary

## Chaos Engineering Test Schedule

Run quarterly (or after any major infrastructure change):

1. Notify on-call team
2. Run `simulate_outage.sh` in staging environment first
3. Record RTO in the incident log
4. Run `restore-primary.sh`
5. Document results in post-mortem

## Incident Severity Classification

| Severity | Condition | Action |
|----------|-----------|--------|
| SEV-1 | Primary region down, failover not triggered | Immediate manual failover |
| SEV-2 | Failover triggered, secondary degraded | Investigate secondary ECS/DB |
| SEV-3 | Replication lag > 30s | Alert, investigate, do not failover yet |
| SEV-4 | Any CloudWatch alarm (CPU, latency, connections) | Investigate, scale if needed |

## Contacts

Update this section with your on-call rotation and escalation path.
