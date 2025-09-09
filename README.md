# Gradio GPU Automation: Full Automation - Gradio Frontend + On-Demand GPU

This project provides a complete, automated infrastructure solution that provisions:

- An **always-on t3.nano EC2** instance hosting a **Gradio UI (frontend)**
- An **on-demand GPU EC2** instance that starts on API request and auto-stops after 30 minutes of inactivity
- All infrastructure defined via **Terraform** with remote state management
- Docker images stored in **ECR** for frontend and GPU backend
- Automation for GPU lifecycle management via **API Gateway + Lambda**
- CI/CD pipeline with **GitHub Actions**

## Quick Start

### Prerequisites
- AWS CLI configured with appropriate credentials
- Terraform >= 1.0
- Docker
- GitHub repository with OIDC configured for AWS

### Bootstrap
```bash
# Create Terraform backend resources
./scripts/bootstrap.sh

# Copy and customize variables
cp infra/terraform.tfvars.example infra/terraform.tfvars
# Edit terraform.tfvars with your values
```

### Deploy
```bash
cd infra
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
```

### Test
```bash
./scripts/smoke_test.sh
```

### Destroy
```bash
cd infra
terraform destroy
```

## Architecture

The solution consists of:
- **VPC** with public/private subnets
- **Frontend EC2** (t3.nano) with Elastic IP running Gradio UI
- **GPU EC2** (g4dn.xlarge) that starts on-demand
- **API Gateway** with Lambda functions for GPU control
- **DynamoDB** for tracking GPU access timestamps
- **ECR** repositories for Docker images
- **CloudWatch** for monitoring and scheduled GPU idle checks

## Documentation

- [Deployment Guide](DEPLOY.md)
- [Security Overview](SECURITY.md)
- [Operations Runbook](OPERATIONS.md)
- [Contributing Guidelines](CONTRIBUTING.md)

## Cost Estimate

Monthly costs (approximate):
- t3.nano (always-on): $3-5
- EBS storage: $2-4
- GPU g4dn.xlarge: $0.60/hour (only when running)
- Other services: $1-10

See `cost_estimate.csv` for detailed breakdown.