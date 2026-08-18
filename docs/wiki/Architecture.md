# Architecture

## Overview

A multi-region, active-passive e-commerce backend deployed across **us-east-1** (primary) and **us-west-2** (secondary). Traffic normally flows through the primary region; Route 53 health checks detect failures and automatically route to the secondary within ~60 seconds.

## Architecture Diagram

```
Internet
    │
    ▼
┌─────────────────────────────────────────┐
│  AWS Route 53 (Failover Routing Policy) │
│  api.example.com                        │
│  ├── PRIMARY  → ALB (us-east-1)         │
│  └── SECONDARY → ALB (us-west-2)        │
└───────────────────┬─────────────────────┘
                    │ (health-check driven)
        ┌───────────┴───────────┐
        ▼                       ▼
┌──── us-east-1 ────┐  ┌── us-west-2 (warm standby) ──┐
│                   │  │                               │
│  WAF WebACL       │  │  WAF WebACL                   │
│      │            │  │      │                        │
│  ALB (3 AZs)      │  │  ALB (3 AZs)                  │
│      │            │  │      │                        │
│  ECS Fargate      │  │  ECS Fargate                  │
│  (Fargate+Spot)   │  │  (Fargate+Spot, warm)         │
│      │            │  │      │                        │
│  Aurora Writer    │  │  Aurora Reader                │
│  (PostgreSQL 15)  │◄─┤  (Global DB Replica)          │
└───────────────────┘  └───────────────────────────────┘
         ▲
         │ Global Replication (~<1s lag)
```

## Components

### Compute: Amazon ECS (Fargate)

- Cluster per region with **Container Insights** enabled
- Capacity split: 30% FARGATE (guaranteed) + 70% FARGATE_SPOT (cost-optimized)
- Auto-scaling on CPU (target 70%) and memory (target 80%), 2–20 tasks
- Deployment circuit breaker with automatic rollback on failure
- Task definition pinned to immutable ECR image tag (SHA-based)

### Load Balancing: Application Load Balancer

- HTTPS only (HTTP → 301 redirect)
- TLS 1.3 minimum (`ELBSecurityPolicy-TLS13-1-2-2021-06`)
- Access logs to S3 (90-day retention)
- Drop invalid headers enabled
- Deletion protection on primary

### Security: AWS WAF

Four rule groups in order of priority:

| Priority | Rule | Action |
|----------|------|--------|
| 5 | Rate limit: 1000 req/5min per IP | Block |
| 10 | AWSManagedRulesCommonRuleSet | Block |
| 20 | AWSManagedRulesKnownBadInputsRuleSet | Block |
| 30 | AWSManagedRulesSQLiRuleSet | Block |

### Database: Aurora Global Database (PostgreSQL 15)

- **Global cluster** spans both regions
- Primary writer in us-east-1 with 2 instances (writer + reader)
- Secondary reader cluster in us-west-2 with 1 instance
- Typical replication lag: < 1 second
- Encrypted at rest (KMS CMK), in transit (TLS)
- Automated backups: 7-day retention, daily snapshots at 03:00 UTC
- Enhanced monitoring (60s) + Performance Insights (7-day)

### DNS: Route 53

- **Failover routing policy** on `api.<domain>`
  - PRIMARY record → us-east-1 ALB (with health check)
  - SECONDARY record → us-west-2 ALB (promoted when primary fails)
- Health check: HTTPS `/health` every 30s, 3 consecutive failures = unhealthy
- CloudWatch alarm fires when primary health check fails

### Secrets Management

- Database credentials in AWS Secrets Manager (KMS-encrypted)
- ECS task retrieves secrets at startup via task execution role
- Secret ARN injected as environment variable; never in image or repository
- Automatic rotation supported via Secrets Manager rotation Lambda

### Networking

- VPC per region with isolated public, private, and database subnet tiers
- NAT Gateways per AZ (no cross-AZ NAT traffic)
- VPC Flow Logs → CloudWatch Logs (30-day retention)
- Strict security groups: ALB only accepts 80/443 from internet; ECS only accepts app port from ALB; Aurora only accepts 5432 from ECS

## Data Flow

1. Client → Route 53 → ALB (primary or secondary depending on health)
2. ALB → WAF inspection → ECS Fargate task
3. ECS task → Secrets Manager (on cold start, cached thereafter)
4. ECS task → Aurora cluster endpoint (writer) or reader endpoint (read-heavy paths)

## Deployment Order

1. `terraform/environments/global` — Route 53 zone, Aurora Global Cluster, ECR
2. `terraform/environments/primary` — Full primary stack
3. `terraform/environments/secondary` — Secondary stack (attaches to global cluster)
4. `terraform/environments/dns` — Route 53 failover records (reads outputs from primary + secondary)
