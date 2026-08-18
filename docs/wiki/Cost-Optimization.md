# Cost Optimization Strategy

## Strategy Overview

The architecture applies cost controls at every layer without compromising reliability or security. The secondary region is kept warm but lean, scaling up only when traffic is received during failover.

## Compute: Fargate Spot

**Saving: 40–70% vs on-demand Fargate**

The ECS service uses a mixed capacity provider strategy:

| Capacity Provider | Base | Weight | Purpose |
|-------------------|------|--------|---------|
| `FARGATE` | 1 | 30% | Guaranteed capacity (never interrupted) |
| `FARGATE_SPOT` | 0 | 70% | Spot instances (2-minute reclaim notice) |

The deployment circuit breaker ensures that if Spot interruptions cause a rollback, the service falls back to on-demand automatically.

```hcl
# terraform/modules/compute/main.tf
capacity_provider_strategy {
  capacity_provider = "FARGATE"
  base              = 1
  weight            = 30
}
capacity_provider_strategy {
  capacity_provider = "FARGATE_SPOT"
  weight            = 70
}
```

## Compute: Auto Scaling

Tasks scale between 2–20 (primary) and 1–20 (secondary) based on:

- **CPU**: Target tracking at 70% — adds tasks before CPU saturates
- **Memory**: Target tracking at 80%
- **Scale-in cooldown**: 300s — prevents thrashing
- **Scale-out cooldown**: 60s — fast response to traffic spikes

Secondary region runs minimum 1 task (not 2) outside of failover events, saving ~50% secondary compute cost during normal operations.

## Database: Aurora Serverless v2 (Migration Path)

Current deployment uses provisioned `db.r7g.large` instances. For workloads with variable traffic, migrating to **Aurora Serverless v2** can reduce costs by 60–80% during low-traffic periods.

Aurora Serverless v2 scales in 0.5 ACU increments, billing per ACU-hour:

```hcl
serverlessv2_scaling_configuration {
  min_capacity = 0.5
  max_capacity = 16
}
```

Migration path: change `instance_class` to `db.serverless` and add the scaling configuration block.

## Storage: S3 Lifecycle Policies

ALB access logs and Terraform state are subject to lifecycle rules:

| Bucket | Transition | Expiration |
|--------|-----------|------------|
| ALB logs | — | 90 days |
| Terraform state | — | Never (versioned) |

Old Terraform state versions are cleaned up after 90 days via a lifecycle rule.

## Networking: NAT Gateway Optimization

Three NAT Gateways are deployed (one per AZ) for HA. In the secondary region, this can be reduced to one NAT Gateway during normal operation and scaled back during failover if cross-AZ NAT cost is a concern.

## ECR: Image Lifecycle Policy

ECR retains only the 20 most recent images, preventing unbounded storage growth:

```json
{
  "rules": [{
    "rulePriority": 1,
    "description": "Retain only the last 20 images",
    "selection": { "tagStatus": "any", "countType": "imageCountMoreThan", "countNumber": 20 },
    "action": { "type": "expire" }
  }]
}
```

## CloudWatch: Log Retention

All log groups have explicit retention policies to avoid unbounded log storage:

| Log Group | Retention |
|-----------|-----------|
| ECS application logs | 30 days |
| VPC Flow Logs | 30 days |
| WAF logs | 90 days |
| RDS logs | 7 days (via Aurora setting) |

## Estimated Monthly Cost (us-east-1, 2 tasks, r7g.large)

| Component | Monthly Est. |
|-----------|-------------|
| ECS Fargate (2 vCPU avg, ~30% on-demand) | ~$30 |
| ECS Fargate Spot (70%) | ~$15 |
| ALB | ~$20 |
| Aurora 2× db.r7g.large | ~$200 |
| NAT Gateway (3× AZ) | ~$100 |
| Route 53 health checks (2) | ~$2 |
| WAF | ~$10 |
| Secrets Manager | ~$1 |
| **Total Primary** | **~$378/mo** |
| Secondary (1 task, 1 DB instance, lean) | ~$200/mo |
| **Combined** | **~$578/mo** |

> Actual cost varies with traffic. Enable AWS Cost Explorer anomaly detection and set billing alarms at 110% of baseline.

## Cost Monitoring

1. Enable **AWS Cost Explorer** with daily granularity
2. Set up **Cost Anomaly Detection** for the `ecommerce` cost allocation tag
3. Create a **billing alarm** in CloudWatch when monthly spend exceeds threshold
4. Tag all resources with `Project=ecommerce` for cost allocation reports
