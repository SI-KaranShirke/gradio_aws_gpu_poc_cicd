# Operations Runbook

This runbook provides step-by-step procedures for common operational tasks and troubleshooting scenarios.

## Table of Contents

1. [Daily Operations](#daily-operations)
2. [Instance Management](#instance-management)
3. [Container Management](#container-management)
4. [Monitoring and Alerts](#monitoring-and-alerts)
5. [Troubleshooting](#troubleshooting)
6. [Maintenance Procedures](#maintenance-procedures)
7. [Emergency Procedures](#emergency-procedures)

## Daily Operations

### Health Checks

**Morning Health Check Routine:**

```bash
# 1. Check overall system status
./scripts/smoke_test.sh

# 2. Check Terraform state
cd infra && terraform plan

# 3. Check recent CloudWatch logs
aws logs tail /aws/lambda/gradio-gpu-automation-prod-gpu-control --since 1h
aws logs tail /aws/ec2/gradio-gpu-automation-prod-frontend-system --since 1h

# 4. Verify API endpoints
curl https://your-api-gateway-url/status
```

### Cost Monitoring

```bash
# Check current month costs (requires AWS CLI with cost explorer permissions)
aws ce get-cost-and-usage \
    --time-period Start=2024-01-01,End=2024-01-31 \
    --granularity MONTHLY \
    --metrics BlendedCost \
    --group-by Type=DIMENSION,Key=SERVICE
```

## Instance Management

### Frontend Instance Operations

#### Restart Frontend Container
```bash
# Via SSM (recommended)
aws ssm send-command \
    --instance-ids i-1234567890abcdef0 \
    --document-name "AWS-RunShellScript" \
    --parameters 'commands=["sudo systemctl restart gradio"]'

# Via SSH (if SSM unavailable)
ssh -i your-key.pem ec2-user@frontend-ip
sudo systemctl restart gradio
sudo systemctl status gradio
```

#### Check Frontend Logs
```bash
# System logs
aws logs tail /aws/ec2/gradio-gpu-automation-prod-frontend-system --follow

# Container logs via SSH
ssh -i your-key.pem ec2-user@frontend-ip
sudo docker logs gradio-frontend --follow
```

#### Update Frontend Image
```bash
# 1. Push new image to ECR (via CI/CD or manually)
# 2. Restart container to pull latest
aws ssm send-command \
    --instance-ids i-1234567890abcdef0 \
    --document-name "AWS-RunShellScript" \
    --parameters 'commands=["sudo systemctl restart gradio"]'
```

### GPU Instance Operations

#### Manual GPU Start/Stop
```bash
# Start GPU instance
curl -X POST https://your-api-gateway-url/start

# Check status
curl https://your-api-gateway-url/status

# Stop GPU instance (emergency)
aws ec2 stop-instances --instance-ids i-0987654321fedcba0
```

#### Check GPU Instance Health
```bash
# 1. Check instance status
aws ec2 describe-instances --instance-ids i-0987654321fedcba0

# 2. Check system logs
aws logs tail /aws/ec2/gradio-gpu-automation-prod-gpu-system --follow

# 3. SSH into instance (if running)
ssh -i your-key.pem ec2-user@gpu-private-ip
sudo docker logs gpu-backend --follow
```

#### Update GPU AMI
```bash
# 1. Update terraform.tfvars with new AMI ID
gpu_ami_id = "ami-newversion123"

# 2. Apply Terraform changes
cd infra
terraform plan
terraform apply

# Note: This will replace the GPU instance
```

## Container Management

### Docker Operations

#### Pull Latest Images
```bash
# On frontend instance
sudo docker pull your-account.dkr.ecr.region.amazonaws.com/gradio-gpu-automation-frontend:latest
sudo systemctl restart gradio

# On GPU instance
sudo docker pull your-account.dkr.ecr.region.amazonaws.com/gradio-gpu-automation-gpu:latest
sudo systemctl restart gpu-backend
```

#### Container Troubleshooting
```bash
# Check container status
sudo docker ps -a

# View container logs
sudo docker logs container-name --tail 100

# Execute into running container
sudo docker exec -it container-name /bin/bash

# Remove and recreate container
sudo docker stop container-name
sudo docker rm container-name
sudo systemctl start service-name
```

### ECR Management

#### Clean Up Old Images
```bash
# List images
aws ecr list-images --repository-name gradio-gpu-automation-frontend

# Delete specific image
aws ecr batch-delete-image \
    --repository-name gradio-gpu-automation-frontend \
    --image-ids imageTag=old-tag

# Lifecycle policies handle automatic cleanup
```

## Monitoring and Alerts

### CloudWatch Dashboards

#### Create Custom Dashboard
```bash
# Use AWS Console or CLI to create dashboards monitoring:
# - EC2 instance CPU/Memory
# - Lambda function duration/errors
# - API Gateway request count/latency
# - DynamoDB read/write capacity
```

### Key Metrics to Monitor

1. **Frontend Instance**:
   - CPU Utilization < 80%
   - Memory Utilization < 80%
   - Disk Usage < 90%
   - HTTP response time < 5s

2. **GPU Instance**:
   - GPU Utilization (when running)
   - Memory Usage
   - Container Health
   - Auto-stop functionality

3. **Lambda Functions**:
   - Duration < 30s
   - Error rate < 1%
   - Throttles = 0

4. **API Gateway**:
   - 4xx error rate < 5%
   - 5xx error rate < 1%
   - Latency < 2s

### Setting Up Alarms

```bash
# Example: High CPU alarm for frontend
aws cloudwatch put-metric-alarm \
    --alarm-name "Frontend-High-CPU" \
    --alarm-description "Frontend instance high CPU" \
    --metric-name CPUUtilization \
    --namespace AWS/EC2 \
    --statistic Average \
    --period 300 \
    --threshold 80 \
    --comparison-operator GreaterThanThreshold \
    --dimensions Name=InstanceId,Value=i-1234567890abcdef0 \
    --evaluation-periods 2
```

## Troubleshooting

### Common Issues and Solutions

#### 1. Frontend Not Accessible

**Symptoms**: Cannot reach Gradio UI
**Diagnosis**:
```bash
# Check instance status
aws ec2 describe-instances --instance-ids i-frontend

# Check security groups
aws ec2 describe-security-groups --group-ids sg-frontend

# Check container status
ssh -i key.pem ec2-user@frontend-ip
sudo docker ps
sudo systemctl status gradio
```

**Solutions**:
- Restart container: `sudo systemctl restart gradio`
- Check security group allows port 7860
- Verify Elastic IP attachment
- Check CloudWatch logs for errors

#### 2. GPU Instance Won't Start

**Symptoms**: API returns error when starting GPU
**Diagnosis**:
```bash
# Check Lambda logs
aws logs tail /aws/lambda/gradio-gpu-automation-prod-gpu-control --since 30m

# Check instance status
aws ec2 describe-instances --instance-ids i-gpu

# Check IAM permissions
aws iam simulate-principal-policy \
    --policy-source-arn arn:aws:iam::account:role/lambda-role \
    --action-names ec2:StartInstances \
    --resource-arns arn:aws:ec2:region:account:instance/i-gpu
```

**Solutions**:
- Check Lambda function has correct permissions
- Verify instance is in correct state (stopped)
- Check AWS service limits
- Review CloudWatch logs for specific errors

#### 3. GPU Auto-Stop Not Working

**Symptoms**: GPU instance doesn't stop after idle timeout
**Diagnosis**:
```bash
# Check idle check Lambda logs
aws logs tail /aws/lambda/gradio-gpu-automation-prod-gpu-idle-check --since 1h

# Check DynamoDB table
aws dynamodb get-item \
    --table-name gradio-gpu-automation-prod-gpu-access \
    --key '{"resource":{"S":"gpu-instance"}}'

# Check CloudWatch Events rule
aws events list-rules --name-prefix gradio-gpu-automation-prod-gpu-idle
```

**Solutions**:
- Verify CloudWatch Events rule is enabled
- Check Lambda function permissions
- Verify DynamoDB table access
- Check idle timeout configuration

#### 4. Docker Image Pull Failures

**Symptoms**: Containers fail to start with image pull errors
**Diagnosis**:
```bash
# Check ECR repositories
aws ecr describe-repositories

# Test ECR login
aws ecr get-login-password --region region | docker login --username AWS --password-stdin account.dkr.ecr.region.amazonaws.com

# Check IAM permissions
aws iam get-role-policy --role-name ec2-role --policy-name ecr-policy
```

**Solutions**:
- Verify ECR repositories exist
- Check IAM instance profile has ECR permissions
- Ensure images are pushed to ECR
- Restart Docker daemon if needed

### Log Analysis

#### Important Log Locations

1. **Frontend System Logs**: `/aws/ec2/gradio-gpu-automation-prod-frontend-system`
2. **GPU System Logs**: `/aws/ec2/gradio-gpu-automation-prod-gpu-system`
3. **Lambda Control Logs**: `/aws/lambda/gradio-gpu-automation-prod-gpu-control`
4. **Lambda Idle Check Logs**: `/aws/lambda/gradio-gpu-automation-prod-gpu-idle-check`

#### Log Analysis Commands

```bash
# Search for errors in last hour
aws logs filter-log-events \
    --log-group-name /aws/lambda/gradio-gpu-automation-prod-gpu-control \
    --start-time $(date -d '1 hour ago' +%s)000 \
    --filter-pattern "ERROR"

# Get specific time range
aws logs filter-log-events \
    --log-group-name /aws/ec2/gradio-gpu-automation-prod-frontend-system \
    --start-time 1640995200000 \
    --end-time 1641081600000
```

## Maintenance Procedures

### Regular Maintenance Tasks

#### Weekly Tasks
- [ ] Review CloudWatch logs for errors
- [ ] Check system resource utilization
- [ ] Verify backup procedures
- [ ] Review security group rules
- [ ] Check for OS/package updates

#### Monthly Tasks
- [ ] Review and optimize costs
- [ ] Update AMIs if needed
- [ ] Review and update documentation
- [ ] Test disaster recovery procedures
- [ ] Security audit and review

### Update Procedures

#### OS Updates
```bash
# For Amazon Linux 2 instances
ssh -i key.pem ec2-user@instance-ip
sudo yum update -y
sudo reboot  # if kernel updates
```

#### Application Updates
```bash
# Update via CI/CD pipeline (recommended)
git push origin main  # Triggers GitHub Actions

# Manual update
docker pull new-image:tag
sudo systemctl restart service-name
```

#### Infrastructure Updates
```bash
# Update Terraform configuration
cd infra
terraform plan
terraform apply
```

### Change Idle Timeout

```bash
# 1. Update terraform.tfvars
idle_minutes = 60  # Change from 30 to 60 minutes

# 2. Apply changes
cd infra
terraform apply

# 3. Verify Lambda environment variable updated
aws lambda get-function-configuration \
    --function-name gradio-gpu-automation-prod-gpu-idle-check
```

## Emergency Procedures

### System Outage Response

#### 1. Immediate Assessment
```bash
# Check all critical components
curl https://api-gateway-url/status  # API Gateway
curl http://frontend-ip:7860/health  # Frontend
aws ec2 describe-instances --instance-ids i-frontend i-gpu  # Instances
```

#### 2. Service Recovery
```bash
# Restart frontend service
aws ssm send-command \
    --instance-ids i-frontend \
    --document-name "AWS-RunShellScript" \
    --parameters 'commands=["sudo systemctl restart gradio"]'

# Force start GPU if needed
aws ec2 start-instances --instance-ids i-gpu
```

#### 3. Rollback Procedures
```bash
# Rollback to previous Terraform state
cd infra
terraform apply -target=module.specific_module

# Rollback Docker images
docker pull previous-image:tag
sudo systemctl restart service
```

### Security Incident Response

#### 1. Immediate Containment
```bash
# Block suspicious IP in security group
aws ec2 authorize-security-group-ingress \
    --group-id sg-frontend \
    --protocol tcp \
    --port 22 \
    --source-group sg-admin-only

# Stop compromised instance
aws ec2 stop-instances --instance-ids i-compromised
```

#### 2. Investigation
```bash
# Review access logs
aws logs filter-log-events \
    --log-group-name /aws/lambda/gradio-gpu-automation-prod-gpu-control \
    --filter-pattern "suspicious-pattern"

# Check CloudTrail (if enabled)
aws logs filter-log-events \
    --log-group-name CloudTrail/APIGateway \
    --filter-pattern "sourceIPAddress"
```

### Disaster Recovery

#### 1. Complete System Recovery
```bash
# 1. Restore from Terraform
cd infra
terraform destroy  # If needed
terraform apply

# 2. Rebuild Docker images
# Trigger CI/CD pipeline or build manually

# 3. Verify system functionality
./scripts/smoke_test.sh
```

#### 2. Data Recovery
```bash
# DynamoDB point-in-time recovery (if enabled)
aws dynamodb restore-table-to-point-in-time \
    --source-table-name gradio-gpu-automation-prod-gpu-access \
    --target-table-name gradio-gpu-automation-prod-gpu-access-restored \
    --restore-date-time 2024-01-01T12:00:00.000Z
```

## Contact Information

### Escalation Procedures
1. **Level 1**: Check this runbook and attempt self-resolution
2. **Level 2**: Contact DevOps team
3. **Level 3**: Contact AWS Support (if needed)

### Key Contacts
- **DevOps Team**: devops@company.com
- **Security Team**: security@company.com
- **AWS Support**: [AWS Support Case]

### External Resources
- **AWS Documentation**: https://docs.aws.amazon.com/
- **Terraform Documentation**: https://registry.terraform.io/
- **Docker Documentation**: https://docs.docker.com/

---

**Note**: This runbook should be updated regularly as procedures change and new issues are discovered. All team members should be familiar with these procedures.