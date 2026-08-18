# AWS Hosted E-Commerce Backend

Multi-region, highly available e-commerce backend with automated disaster recovery, built on AWS and managed entirely with Terraform.

[![CI](https://github.com/mohamed-elsodany/aws-hosted-e-commerce-backend/actions/workflows/ci.yml/badge.svg)](https://github.com/mohamed-elsodany/aws-hosted-e-commerce-backend/actions/workflows/ci.yml)
[![Deploy](https://github.com/mohamed-elsodany/aws-hosted-e-commerce-backend/actions/workflows/deploy.yml/badge.svg)](https://github.com/mohamed-elsodany/aws-hosted-e-commerce-backend/actions/workflows/deploy.yml)

---

## Architecture at a Glance

```
                     ┌─────────────────────────┐
                     │  Route 53 (Failover)     │
                     │  api.example.com         │
                     └──────┬──────────┬────────┘
                            │          │ (health-check driven)
                     ┌──────▼──┐   ┌───▼──────┐
                     │PRIMARY  │   │SECONDARY │
                     │us-east-1│   │us-west-2 │
                     │         │   │(standby) │
                     │ WAF     │   │ WAF      │
                     │ ALB     │   │ ALB      │
                     │ ECS     │   │ ECS      │
                     │ Aurora  │──►│ Aurora   │
                     │ Writer  │   │ Reader   │
                     └─────────┘   └──────────┘
```

| Target | Value |
|--------|-------|
| RTO | < 60 seconds |
| RPO | < 1 second |
| Regions | us-east-1 (primary), us-west-2 (secondary) |
| Availability Zones | 3 per region |

---

## Key Components

| Layer | Service | Details |
|-------|---------|---------|
| **Compute** | Amazon ECS (Fargate) | Multi-AZ, Fargate + Fargate Spot (70/30 split) |
| **Load Balancer** | Application Load Balancer | HTTPS only, TLS 1.3, access logs to S3 |
| **WAF** | AWS WAF v2 | Rate limiting, OWASP CRS, SQLi, Known Bad Inputs |
| **DNS** | Route 53 | Failover routing with 30s health checks |
| **Database** | Aurora Global Database (PostgreSQL 15) | Cross-region replication, < 1s lag |
| **Secrets** | AWS Secrets Manager | KMS-encrypted, injected at task startup |
| **Encryption** | AWS KMS (CMK) | Per-environment keys, automatic annual rotation |
| **IaC** | Terraform 1.6+ | Modular, remote state in S3 + DynamoDB lock |

---

## Repository Structure

```
.
├── app/                        # Node.js Express API
│   ├── src/
│   │   ├── routes/             # products, orders, health endpoints
│   │   ├── db/                 # connection pool, schema
│   │   └── middleware/
│   ├── Dockerfile              # Multi-stage, non-root user
│   └── package.json
├── terraform/
│   ├── modules/
│   │   ├── networking/         # VPC, subnets, NAT, security groups
│   │   ├── compute/            # ECS, ALB, auto-scaling, alarms
│   │   ├── security/           # WAF, KMS, Secrets Manager, S3 logs
│   │   ├── database/           # Aurora cluster, monitoring
│   │   └── dns/                # Route 53 health checks, failover records
│   └── environments/
│       ├── global/             # Aurora Global Cluster, ECR, Route 53 zone
│       ├── primary/            # us-east-1 full stack
│       ├── secondary/          # us-west-2 full stack
│       └── dns/                # Failover DNS records
├── chaos/
│   ├── simulate_outage.sh      # Simulates primary region failure
│   ├── verify_failover.sh      # Validates secondary is serving traffic
│   └── restore-primary.sh      # Restores primary region
├── docs/
│   └── wiki/                   # Source for GitHub Wiki
└── .github/
    └── workflows/
        ├── ci.yml              # Lint, test, scan, validate
        ├── deploy.yml          # Build image, deploy to ECS
        ├── terraform-plan.yml  # Plan on PRs (posts as comment)
        ├── terraform-apply.yml # Apply on merge to main
        ├── dr-failover.yml     # Manual DR trigger
        └── wiki-sync.yml       # Syncs docs/wiki → GitHub Wiki
```

---

## Disaster Recovery

Failover is **automatic** for compute and DNS. Aurora promotion is manual (run once per actual outage).

### Automated path (no action required)
1. Primary ALB health check fails 3× in 30s
2. Route 53 promotes secondary record
3. DNS TTL expires; traffic shifts to us-west-2
4. Secondary ECS tasks (kept warm) serve requests

### Manual failover (CLI)
```bash
export PRIMARY_REGION=us-east-1
export SECONDARY_REGION=us-west-2
export PROJECT=ecommerce
export API_DOMAIN=api.example.com

./chaos/simulate_outage.sh
```

### Verify failover
```bash
./chaos/verify_failover.sh
```

### Restore primary
```bash
./chaos/restore-primary.sh
```

See the [Disaster Recovery Runbook](../../wiki/Disaster-Recovery-Runbook) for the full procedure including Aurora promotion steps.

---

## Cost Optimization

| Strategy | Saving |
|----------|--------|
| **Fargate Spot** (70% of tasks) | 40–70% vs on-demand |
| **Secondary region warm standby** (1 task, 1 DB instance) | ~50% vs mirrored primary |
| **Auto-scaling** (scale to zero overnight if needed) | Variable |
| **ECR lifecycle policy** (keep 20 images) | Minimal but continuous |
| **CloudWatch log retention** (30–90 days) | Prevents unbounded growth |
| **Aurora Serverless v2 migration path** | 60–80% on variable workloads |

Estimated combined cost: **~$578/month** at baseline (2 primary tasks, 1 secondary task, `db.r7g.large` instances). See [Cost Optimization](../../wiki/Cost-Optimization) for full breakdown.

---

## CI/CD Pipeline

```
PR opened
  └── ci.yml: lint → test → docker build → trivy scan → tf validate
  └── terraform-plan.yml: plan all environments → post as PR comment

Merge to main
  └── deploy.yml: build → push ECR → deploy primary → smoke test → deploy secondary
  └── terraform-apply.yml: apply global → primary → secondary → dns (if tf changed)

Manual trigger (GitHub Actions)
  └── dr-failover.yml: failover-to-secondary | restore-primary | status
```

---

## Local Development

```bash
# Start full stack (API + PostgreSQL)
docker compose up

# Run tests
cd app && npm test

# Endpoints
curl http://localhost:3000/health
curl http://localhost:3000/api/v1/products
curl http://localhost:3000/api/v1/orders
```

---

## Security Highlights

- **WAF**: Rate limiting + OWASP CRS + SQLi + Known Bad Inputs managed rule groups
- **Zero long-lived credentials**: GitHub Actions uses OIDC; app uses task IAM roles
- **Secrets Manager**: DB credentials never in env vars, image layers, or git
- **TLS 1.3** minimum on ALB; HTTPS-only
- **Image scanning**: Trivy on every CI build blocks CRITICAL/HIGH CVEs
- **Immutable ECR tags**: Production always runs SHA-pinned images
- **Private networking**: ECS and Aurora in private subnets; no public endpoints

See [Security](../../wiki/Security) for the full threat model and compliance notes.

---

## Documentation

Full documentation is available in the [GitHub Wiki](../../wiki):

- [Architecture](../../wiki/Architecture)
- [Disaster Recovery Runbook](../../wiki/Disaster-Recovery-Runbook)
- [Deployment Guide](../../wiki/Deployment-Guide)
- [Cost Optimization](../../wiki/Cost-Optimization)
- [Security](../../wiki/Security)

---

## Getting Started

See the [Deployment Guide](../../wiki/Deployment-Guide) for step-by-step first-time setup instructions, including OIDC configuration, certificate provisioning, and Terraform bootstrap.
