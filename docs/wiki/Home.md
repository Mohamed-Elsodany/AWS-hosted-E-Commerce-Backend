# AWS Hosted E-Commerce Backend — Wiki

Welcome to the project wiki. This covers architecture, operations, security, and cost strategy for the multi-region, highly available e-commerce backend.

## Contents

| Page | Description |
|------|-------------|
| [Architecture](Architecture) | System design, component overview, data flow |
| [Disaster Recovery](Disaster-Recovery-Runbook) | Failover procedures, RTO/RPO targets, chaos testing |
| [Deployment Guide](Deployment-Guide) | First-time setup, CI/CD, Terraform workflow |
| [Cost Optimization](Cost-Optimization) | Spend controls, Fargate Spot, scaling policies |
| [Security](Security) | WAF rules, IAM design, secrets management, compliance |

## Quick Reference

| Resource | Primary (us-east-1) | Secondary (us-west-2) |
|----------|--------------------|-----------------------|
| ECS Cluster | `ecommerce-primary` | `ecommerce-secondary` |
| ALB | `ecommerce-primary-alb` | `ecommerce-secondary-alb` |
| Aurora Cluster | `ecommerce-primary` | `ecommerce-secondary` (reader) |
| API Endpoint | `https://api.<domain>` | Automatic failover target |

## Runbook Shortcuts

```bash
# Check system status
./chaos/verify_failover.sh

# Trigger DR test
./chaos/simulate_outage.sh

# Restore primary
./chaos/restore-primary.sh
```
