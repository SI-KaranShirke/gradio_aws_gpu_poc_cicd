# Deployment Guide

This guide walks you through deploying the Gradio GPU Automation automation infrastructure from scratch.

## Prerequisites

Before you begin, ensure you have:

- **AWS CLI** configured with appropriate credentials
- **Terraform** >= 1.0 installed
- **Docker** installed (for building images locally)
- **Git** for cloning and managing the repository
- An **AWS account** with sufficient permissions
- A **GitHub repository** with OIDC configured for AWS (for CI/CD)

## Step 1: Clone and Setup

```bash
# Clone the repository
git clone <your-repo-url>
cd gradio-gpu-automation-automation

# Make scripts executable
chmod +x scripts/*.sh
```

## Step 2: Bootstrap Backend Resources

The first step is to create the S3 bucket and DynamoDB table for Terraform remote state:

```bash
# Run the bootstrap script
./scripts/bootstrap.sh
```

This script will:
- Create a unique S3 bucket for Terraform state
- Create a DynamoDB table for state locking
- Update `infra/backend.hcl` with the actual resource names
- Save configuration to `bootstrap-config.txt`

## Step 3: Configure Variables

Copy and customize the Terraform variables:

```bash
# Copy the example file
cp infra/terraform.tfvars.example infra/terraform.tfvars

# Edit the variables file
nano infra/terraform.tfvars
```

### Required Variables

Update these variables in `terraform.tfvars`:

```hcl
# Project Configuration
project     = "gradio-gpu-automation"
environment = "prod"
aws_region  = "ap-south-1"  # Change to your preferred region

# EC2 Configuration
ssh_key_name = "your-key-pair-name"  # REQUIRED: Your AWS key pair

# Network Security
admin_ip_ranges = ["YOUR.IP.ADDRESS/32"]  # REQUIRED: Your IP for SSH access

# Optional: Custom GPU AMI (leave empty to use AWS Deep Learning AMI)
# gpu_ami_id = "ami-xxxxxxxxx"
```

### Optional Variables

You can also customize:
- Instance types (`frontend_instance_type`, `gpu_instance_type`)
- Storage sizes (`gpu_root_volume_gb`, `frontend_root_volume_gb`)
- ECR repository names
- Auto-stop timeout (`idle_minutes`)

## Step 4: Deploy Infrastructure

Initialize and deploy Terraform:

```bash
cd infra

# Initialize Terraform with remote backend
terraform init -backend-config=backend.hcl

# Review the plan
terraform plan

# Apply the infrastructure
terraform apply
```

The deployment will create:
- VPC with public/private subnets
- Security groups
- ECR repositories
- EC2 instances (frontend always-on, GPU stopped)
- Lambda functions for GPU control
- API Gateway
- DynamoDB table
- IAM roles and policies

## Step 5: Build and Push Docker Images

After infrastructure is deployed, build and push the Docker images:

```bash
# Get ECR login
aws ecr get-login-password --region ap-south-1 | docker login --username AWS --password-stdin <account-id>.dkr.ecr.ap-south-1.amazonaws.com

# Build and push frontend image
cd app/frontend
docker build -t <frontend-ecr-url>:latest -f Dockerfile.frontend .
docker push <frontend-ecr-url>:latest

# Build and push GPU image
cd ../gpu
docker build -t <gpu-ecr-url>:latest -f Dockerfile.gpu .
docker push <gpu-ecr-url>:latest
```

Replace `<frontend-ecr-url>` and `<gpu-ecr-url>` with the actual ECR repository URLs from Terraform outputs.

## Step 6: Configure CI/CD (Optional)

If you want to set up automated CI/CD with GitHub Actions:

### 6.1 Configure GitHub OIDC

First, set up OIDC in your AWS account:

```bash
# Create OIDC provider (one-time setup)
aws iam create-open-id-connect-provider \
    --url https://token.actions.githubusercontent.com \
    --client-id-list sts.amazonaws.com \
    --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

### 6.2 Set GitHub Secrets

Add these secrets to your GitHub repository:

- `AWS_CI_ROLE_ARN`: ARN of the CI role (from Terraform output)
- `ECR_FRONTEND_REPO_NAME`: Name of frontend ECR repository
- `ECR_GPU_REPO_NAME`: Name of GPU ECR repository
- `FRONTEND_INSTANCE_ID`: ID of frontend EC2 instance

### 6.3 Update CI Role Trust Policy

Update the CI role trust policy to include your specific GitHub repository:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT-ID:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": "repo:YOUR-ORG/YOUR-REPO:*"
        }
      }
    }
  ]
}
```

## Step 7: Test the Deployment

Run the smoke test to verify everything is working:

```bash
# Run comprehensive smoke test
./scripts/smoke_test.sh
```

This will test:
- API Gateway endpoints
- GPU instance start/stop functionality
- Frontend health checks
- Basic system integration

## Step 8: Access the Application

After successful deployment:

1. **Frontend UI**: Visit the frontend URL (from Terraform output)
2. **API Gateway**: Use the API Gateway URL for direct API calls
3. **SSH Access**: Use your key pair to SSH into instances if needed

### Frontend URL
```bash
# Get frontend URL
cd infra
terraform output frontend_url
```

### API Gateway URL
```bash
# Get API Gateway URL
terraform output api_gateway_url
```

## Troubleshooting

### Common Issues

1. **Bootstrap fails**: Check AWS credentials and permissions
2. **Terraform init fails**: Verify backend.hcl configuration
3. **Instance launch fails**: Check key pair name and AMI availability
4. **Docker push fails**: Ensure ECR repositories exist and you're logged in
5. **GPU won't start**: Check CloudWatch logs and security groups

### Useful Commands

```bash
# Check Terraform outputs
cd infra && terraform output

# View instance logs
aws logs tail /aws/ec2/gradio-gpu-automation-prod-frontend-system --follow

# Check GPU status
curl <api-gateway-url>/status

# Start GPU manually
curl -X POST <api-gateway-url>/start

# SSH into frontend (if needed)
ssh -i your-key.pem ec2-user@<frontend-ip>
```

### Log Locations

- **Frontend logs**: CloudWatch `/aws/ec2/gradio-gpu-automation-prod-frontend-system`
- **GPU logs**: CloudWatch `/aws/ec2/gradio-gpu-automation-prod-gpu-system`
- **Lambda logs**: CloudWatch `/aws/lambda/gradio-gpu-automation-prod-gpu-control`

## Cleanup

To destroy all resources:

```bash
# Destroy Terraform resources
cd infra
terraform destroy

# Remove backend resources (optional)
aws s3 rb s3://your-terraform-bucket --force
aws dynamodb delete-table --table-name gradio-gpu-automation-terraform-locks
```

## Next Steps

After successful deployment:

1. **Monitor**: Set up CloudWatch dashboards and alarms
2. **Secure**: Review and tighten security group rules
3. **Optimize**: Adjust instance types and auto-stop timeouts
4. **Scale**: Consider adding load balancers or multiple GPU instances
5. **Backup**: Set up automated backups for critical data

## Support

For issues or questions:
1. Check the troubleshooting section above
2. Review CloudWatch logs
3. Consult the [Operations Runbook](OPERATIONS.md)
4. Check GitHub issues for known problems