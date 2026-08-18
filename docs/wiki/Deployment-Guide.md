# Deployment Guide

## Prerequisites

- AWS CLI v2, configured with appropriate credentials
- Terraform >= 1.6
- Docker >= 24
- Node.js 20 (for local development)
- AWS accounts with permissions for ECS, RDS, Route 53, WAF, Secrets Manager, KMS, ECR

## Initial Bootstrap (First Time)

### 1. Fork and clone the repository

```bash
git clone https://github.com/<your-org>/aws-hosted-e-commerce-backend.git
cd aws-hosted-e-commerce-backend
```

### 2. Create Terraform state backend

Run this once to create the S3 bucket and DynamoDB table used by all environments:

```bash
cd terraform/environments/global

# Initialize without backend (bootstrap phase)
terraform init -backend=false
terraform apply -target=aws_s3_bucket.tfstate \
               -target=aws_s3_bucket_versioning.tfstate \
               -target=aws_dynamodb_table.tfstate_lock

# Now re-init with the real backend
terraform init -migrate-state
```

### 3. Configure GitHub Secrets

Set the following secrets in your GitHub repository (`Settings → Secrets → Actions`):

| Secret | Description |
|--------|-------------|
| `AWS_ROLE_ARN_PRIMARY` | IAM role ARN for primary region deployments (OIDC) |
| `AWS_ROLE_ARN_SECONDARY` | IAM role ARN for secondary region deployments |
| `DB_PASSWORD` | Aurora master password (minimum 16 chars) |
| `ECR_REPOSITORY_URL` | ECR repository URL from global Terraform output |
| `GLOBAL_CLUSTER_IDENTIFIER` | `ecommerce-global` |
| `ACM_CERT_ARN` | ACM certificate ARN for primary ALB |
| `DOMAIN_NAME` | Your domain (e.g. `example.com`) |

### 4. Set up GitHub OIDC with AWS

Create an OIDC identity provider in each AWS account:

```bash
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

Create an IAM role that trusts the GitHub OIDC provider, scoped to your repository.

### 5. Register your domain in Route 53

```bash
# After terraform apply on global:
terraform output hosted_zone_name_servers
```

Update your domain registrar's nameservers to the values output above.

### 6. Request ACM certificates

Request certificates in both regions (ACM certificates are regional):

```bash
# Primary
aws acm request-certificate \
  --domain-name "api.example.com" \
  --validation-method DNS \
  --region us-east-1

# Secondary
aws acm request-certificate \
  --domain-name "api.example.com" \
  --validation-method DNS \
  --region us-west-2
```

Add the CNAME validation records to Route 53 and wait for validation.

### 7. Deploy infrastructure

```bash
# 1. Global resources (Route 53, Aurora Global Cluster, ECR)
cd terraform/environments/global && terraform apply

# 2. Primary region
cd ../primary && terraform apply \
  -var="global_cluster_identifier=$(cd ../global && terraform output -raw global_cluster_identifier)" \
  -var="acm_certificate_arn=<arn-from-step-6>"

# 3. Secondary region
cd ../secondary && terraform apply \
  -var="global_cluster_identifier=ecommerce-global" \
  -var="acm_certificate_arn=<arn-from-step-6-secondary>"

# 4. DNS failover records
cd ../dns && terraform apply -var="domain_name=example.com"
```

### 8. Apply database schema

```bash
# Connect to primary Aurora cluster via bastion or RDS Data API
psql -h <cluster-endpoint> -U ecommerceadmin -d ecommerce \
  -f app/src/db/schema.sql
```

## CI/CD Workflow

### Pull Request Flow

1. **CI** (`ci.yml`) runs on every PR:
   - ESLint
   - Unit tests with coverage
   - Docker build + Trivy vulnerability scan
   - Terraform fmt check and validate

2. **Terraform Plan** (`terraform-plan.yml`) posts plans as PR comments for all three environments.

### Merge to Main Flow

1. **Deploy** (`deploy.yml`) builds and pushes Docker image to ECR, then deploys to ECS in both regions sequentially (primary first, smoke test, then secondary).
2. **Terraform Apply** (`terraform-apply.yml`) runs if Terraform files changed, applying in order: global → primary → secondary → dns.

## Local Development

```bash
# Start local stack
docker compose up

# Run tests
cd app && npm test

# Lint
npm run lint

# API is available at http://localhost:3000
curl http://localhost:3000/health
```

## Rolling Back a Deployment

```bash
# Find the previous image tag
aws ecr describe-images \
  --repository-name ecommerce/app \
  --query 'sort_by(imageDetails,&imagePushedAt)[-2].imageTags[0]' \
  --output text \
  --region us-east-1

# Trigger workflow_dispatch on deploy.yml with the previous image tag
```
