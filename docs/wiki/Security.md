# Security

## Threat Model

The primary threats addressed by this architecture:

| Threat | Mitigation |
|--------|-----------|
| SQL Injection | WAF SQLi rule set + parameterized queries in application |
| DDoS / volumetric attack | WAF rate limiting (1000 req/5min/IP) + Shield Standard |
| Credential exposure | Secrets Manager (never in env vars, image, or repo) |
| Data exfiltration | VPC private subnets, strict security groups, no public DB |
| Privilege escalation | Least-privilege IAM roles per service |
| Supply chain attack | Trivy image scanning on every build, ECR immutable tags |
| Man-in-the-middle | TLS 1.3 minimum everywhere; HTTP → HTTPS redirect |

## IAM Design

### Principle of Least Privilege

Each component has a dedicated IAM role with only the permissions it needs:

| Role | Permissions |
|------|------------|
| ECS Task Execution Role | ECR pull, Secrets Manager read, CloudWatch Logs write |
| ECS Task Role | CloudWatch PutMetricData, specific log stream write |
| VPC Flow Log Role | CloudWatch Logs write |
| RDS Enhanced Monitoring Role | AWS managed policy `AmazonRDSEnhancedMonitoringRole` |
| GitHub Actions (OIDC) | ECS UpdateService, ECR push, limited Terraform permissions |

GitHub Actions uses **OIDC federation** — no long-lived AWS credentials stored anywhere.

### IAM Boundaries

- No `*` actions in application-level IAM roles
- ECS task roles have no S3, RDS, or IAM permissions
- Terraform state access restricted to deployment pipelines via resource-based policy on S3

## Network Security

### Security Groups (Defense-in-Depth)

```
Internet → ALB Security Group (80, 443)
ALB → App Security Group (3000 from ALB only)
App → DB Security Group (5432 from App only)
```

No direct internet access to ECS tasks or Aurora. Tasks run in private subnets; outbound internet traffic routes through NAT Gateways.

### VPC Flow Logs

All VPC traffic (ACCEPT + REJECT) is logged to CloudWatch Logs with 30-day retention. Use for forensic analysis and anomaly detection.

## WAF Configuration

Rules evaluated in priority order:

1. **Rate Limit** (priority 5): Blocks IPs exceeding 1000 requests per 5-minute window
2. **Common Rules** (priority 10): OWASP Top 10 protection
3. **Known Bad Inputs** (priority 20): Log4j, SSRF, Spring4Shell, etc.
4. **SQLi Rules** (priority 30): SQL injection patterns

WAF logs are stored in CloudWatch Logs (`aws-waf-logs-*`) with 90-day retention, encrypted with KMS.

## Encryption

| Data | Encryption |
|------|-----------|
| Aurora at rest | KMS CMK (per-environment key) |
| EBS (NAT, EC2) | N/A — Fargate has no EBS |
| S3 (ALB logs, TF state) | AES-256 (ALB logs) / KMS (future) |
| Secrets Manager | KMS CMK |
| CloudWatch Logs | KMS CMK |
| Transit (client ↔ ALB) | TLS 1.3 |
| Transit (ALB ↔ ECS) | HTTP (within VPC, SG-controlled) |
| Transit (ECS ↔ Aurora) | TLS (SSL mode in connection pool) |

### KMS Key Policy

Each environment has its own KMS CMK with:
- Root account access (break-glass)
- CloudWatch Logs service principal (for log encryption)
- Key rotation enabled (annual automatic rotation)
- 30-day deletion window

## Secrets Management

Database credentials are stored in AWS Secrets Manager and injected into ECS tasks at startup:

1. Terraform creates the secret with initial credentials
2. ECS Task Execution role has `secretsmanager:GetSecretValue` on the specific ARN
3. Application reads credentials via AWS SDK (not environment variables)
4. Secret rotation can be configured via Secrets Manager Lambda rotator

**Never** store credentials in:
- Source code or git history
- Docker images
- Environment variables passed via task definition (use `secrets:` not `environment:`)
- Terraform `.tfvars` files committed to git

## Container Security

- Multi-stage Docker build (build artifacts not in runtime image)
- Runs as non-root user (`appuser`)
- Read-only filesystem (configure in task definition for hardening)
- No privileged mode
- Trivy vulnerability scanning on every CI build — CRITICAL/HIGH CVEs block merge
- ECR image scanning on push
- Immutable image tags (SHA-based) — no `latest` in production task definitions

## Compliance Considerations

This architecture is designed to support:

- **SOC 2**: Encryption at rest/transit, access logging, least-privilege IAM, audit trails
- **PCI DSS**: WAF, network segmentation, secrets management, TLS enforcement
- **GDPR**: Data residency controls (regional deployment), access logging, encryption

For full compliance certification, additional controls are required (audit logging at application level, data retention policies, etc.).

## Security Incident Response

1. **Detection**: CloudWatch alarms on WAF block rate spikes, health check failures
2. **Containment**: WAF rate limit blocks; scale down affected service; isolate via SG rule change
3. **Investigation**: VPC Flow Logs, WAF logs, ECS container logs in CloudWatch
4. **Recovery**: DR failover if region is compromised
