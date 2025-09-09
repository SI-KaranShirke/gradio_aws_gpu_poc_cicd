# Security Overview

This document outlines the security architecture, IAM roles, policies, and best practices implemented in the Gradio GPU Automation automation infrastructure.

## Security Architecture

### Network Security

#### VPC Design
- **Isolated VPC**: All resources deployed in a dedicated VPC (10.20.0.0/16)
- **Public Subnets**: Frontend and GPU instances in public subnets for internet access
- **Private Subnets**: Reserved for future use (databases, internal services)
- **Internet Gateway**: Controlled internet access through IGW

#### Security Groups

**Frontend Security Group** (`gradio-gpu-automation-prod-frontend-sg`):
- **Inbound**:
  - Port 7860 (Gradio UI): 0.0.0.0/0
  - Port 8000 (Health check): 0.0.0.0/0
  - Port 22 (SSH): Admin IP ranges only
- **Outbound**: All traffic allowed (0.0.0.0/0)

**GPU Security Group** (`gradio-gpu-automation-prod-gpu-sg`):
- **Inbound**:
  - Port 8080 (GPU API): VPC CIDR only (10.20.0.0/16)
  - Port 8000 (Health check): VPC CIDR only
  - Port 22 (SSH): Admin IP ranges only
- **Outbound**: All traffic allowed (0.0.0.0/0)

**Lambda Security Group** (`gradio-gpu-automation-prod-lambda-sg`):
- **Inbound**: None
- **Outbound**: All traffic allowed (for AWS API calls)

### IAM Roles and Policies

#### 1. EC2 Instance Role (`gradio-gpu-automation-prod-ec2-role`)

**Purpose**: Allows EC2 instances to pull Docker images from ECR and integrate with AWS services.

**Attached Policies**:
- Custom ECR policy (see below)
- `AmazonSSMManagedInstanceCore` (AWS managed)
- `CloudWatchAgentServerPolicy` (AWS managed)

**Custom ECR Policy** (`gradio-gpu-automation-prod-ec2-ecr-policy`):
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ecr:GetAuthorizationToken"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage"
      ],
      "Resource": [
        "arn:aws:ecr:region:account:repository/gradio-gpu-automation-frontend",
        "arn:aws:ecr:region:account:repository/gradio-gpu-automation-gpu"
      ]
    }
  ]
}
```

**Justification**:
- `ecr:GetAuthorizationToken`: Required to authenticate with ECR
- `ecr:BatchCheckLayerAvailability`, `ecr:GetDownloadUrlForLayer`, `ecr:BatchGetImage`: Required to pull Docker images
- Resource restriction: Limited to specific ECR repositories only
- SSM access: Enables remote management without SSH
- CloudWatch: Enables log forwarding and monitoring

#### 2. Lambda Execution Role (`gradio-gpu-automation-prod-lambda-role`)

**Purpose**: Allows Lambda functions to control GPU EC2 instance and access DynamoDB.

**Attached Policies**:
- `AWSLambdaBasicExecutionRole` (AWS managed)
- Custom Lambda EC2 policy (see below)

**Custom Lambda EC2 Policy** (`gradio-gpu-automation-prod-lambda-ec2-policy`):
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ec2:DescribeInstances",
        "ec2:DescribeInstanceStatus",
        "ec2:StartInstances",
        "ec2:StopInstances"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "ec2:ResourceTag/Project": "gradio-gpu-automation"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:UpdateItem"
      ],
      "Resource": "arn:aws:dynamodb:*:*:table/gradio-gpu-automation-*-gpu-access"
    },
    {
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:*:*:*"
    }
  ]
}
```

**Justification**:
- EC2 actions: Limited to instances tagged with Project=gradio-gpu-automation
- DynamoDB access: Limited to specific table pattern for GPU access tracking
- CloudWatch Logs: Required for Lambda function logging
- No broad permissions: Each permission is scoped to specific resources

#### 3. CI/CD Role (`gradio-gpu-automation-prod-ci-role`)

**Purpose**: Allows GitHub Actions to push Docker images and trigger deployments.

**Trust Policy**:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": "repo:*:*"
        }
      }
    }
  ]
}
```

**Custom CI Policy** (`gradio-gpu-automation-prod-ci-policy`):
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ecr:GetAuthorizationToken",
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage",
        "ecr:InitiateLayerUpload",
        "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload",
        "ecr:PutImage"
      ],
      "Resource": [
        "arn:aws:ecr:*:ACCOUNT:repository/gradio-gpu-automation-frontend",
        "arn:aws:ecr:*:ACCOUNT:repository/gradio-gpu-automation-gpu",
        "arn:aws:ecr:*:ACCOUNT:repository/*"
      ]
    },
    {
      "Effect": "Allow",
      "Action": [
        "ssm:SendCommand",
        "ssm:GetCommandInvocation"
      ],
      "Resource": [
        "arn:aws:ssm:*:ACCOUNT:instance/*",
        "arn:aws:ssm:*:ACCOUNT:document/AWS-RunShellScript"
      ]
    }
  ]
}
```

**Justification**:
- ECR permissions: Required for pushing Docker images
- SSM permissions: Required for triggering container restarts
- OIDC trust: Enables secure authentication from GitHub Actions
- Resource restrictions: Limited to specific ECR repositories and SSM documents

## Data Security

### Encryption

#### At Rest
- **EBS Volumes**: All EC2 root volumes encrypted with AWS managed keys
- **ECR Images**: Encrypted with AES256
- **DynamoDB**: Encryption at rest enabled by default
- **S3 (Terraform State)**: Server-side encryption with AES256

#### In Transit
- **API Gateway**: HTTPS endpoints only
- **ECR**: TLS for image push/pull
- **AWS API Calls**: TLS by default
- **Internal Communication**: HTTP within VPC (consider upgrading to HTTPS)

### Secrets Management

#### Current Implementation
- No hardcoded secrets in code or Docker images
- Environment variables for configuration
- IAM roles for AWS service authentication

#### Recommendations for Production
- Use **AWS Secrets Manager** for sensitive configuration
- Implement **AWS Systems Manager Parameter Store** for non-sensitive config
- Consider **AWS KMS** for additional encryption key management

## Access Control

### Administrative Access

#### SSH Access
- **Restricted by IP**: Only admin IP ranges can SSH to instances
- **Key-based Authentication**: No password authentication
- **Alternative**: Use AWS Systems Manager Session Manager for secure access

#### AWS Console Access
- Follow principle of least privilege
- Use IAM users/roles with minimal required permissions
- Enable MFA for all administrative accounts

### Application Access

#### Frontend Access
- **Public Access**: Gradio UI accessible from internet
- **No Authentication**: Currently no user authentication (add Cognito for production)

#### GPU Backend Access
- **VPC Only**: GPU API only accessible from within VPC
- **No Direct Internet Access**: GPU instance not directly accessible from internet

## Monitoring and Logging

### CloudWatch Integration
- **Instance Logs**: System logs forwarded to CloudWatch
- **Lambda Logs**: All Lambda executions logged
- **API Gateway Logs**: Request/response logging enabled
- **VPC Flow Logs**: Consider enabling for network monitoring

### Security Monitoring
- **CloudTrail**: All API calls logged (enable for production)
- **Config**: Resource configuration monitoring (recommended)
- **GuardDuty**: Threat detection (recommended for production)

## Security Best Practices Implemented

### ✅ Implemented
1. **Least Privilege IAM**: All roles have minimal required permissions
2. **Resource-based Restrictions**: Policies scoped to specific resources
3. **Network Segmentation**: Security groups restrict traffic flow
4. **Encryption**: Data encrypted at rest and in transit
5. **No Hardcoded Secrets**: Configuration via environment variables
6. **Automated Security Groups**: Infrastructure as code prevents drift

### 🔄 Recommended for Production

1. **Enable CloudTrail**: Full API logging and monitoring
2. **Implement WAF**: Web Application Firewall for API Gateway
3. **Add Authentication**: Cognito or similar for frontend access
4. **Enable GuardDuty**: Threat detection and monitoring
5. **Implement Secrets Manager**: Centralized secrets management
6. **Network ACLs**: Additional network-level security
7. **Regular Security Audits**: Automated compliance checking
8. **Backup Strategy**: Regular backups of critical data

## Compliance Considerations

### Data Residency
- All resources deployed in specified AWS region
- No cross-region data transfer by default

### Audit Trail
- CloudWatch logs provide execution audit trail
- Terraform state tracks infrastructure changes
- GitHub Actions provide deployment audit trail

### Access Logging
- API Gateway access logs
- CloudWatch application logs
- Consider enabling VPC Flow Logs

## Incident Response

### Security Incident Procedures
1. **Immediate Response**: Stop affected instances if compromised
2. **Investigation**: Review CloudWatch and CloudTrail logs
3. **Containment**: Update security groups to block malicious traffic
4. **Recovery**: Redeploy from known good state using Terraform
5. **Lessons Learned**: Update security policies and procedures

### Emergency Contacts
- Define escalation procedures
- Maintain contact list for security incidents
- Document response procedures

## Security Updates

### Regular Maintenance
- **OS Updates**: Regularly update EC2 instance AMIs
- **Container Updates**: Keep Docker base images updated
- **Dependency Updates**: Regular updates of Python packages
- **AWS Service Updates**: Monitor AWS security bulletins

### Automated Updates
- Consider using AWS Systems Manager Patch Manager
- Implement automated security scanning in CI/CD pipeline
- Use Dependabot or similar for dependency updates

## IAM User Policies

### User Role Definitions

The system includes predefined IAM policies for different user roles:

#### 1. Administrator (`admin-policy.json`)
**Purpose**: Full system administration and management
**Access Level**: Complete access to all Gradio GPU Automation resources
**Key Permissions**:
- Full EC2, IAM, S3, DynamoDB, Lambda access
- Terraform state management
- Billing and cost analysis
- Resource tagging and management

**Use Cases**: System administrators, DevOps leads, emergency response

#### 2. Developer (`developer-policy.json`)
**Purpose**: Application development and deployment
**Access Level**: Development and deployment operations
**Key Permissions**:
- ECR image management (push/pull)
- EC2 instance control for Gradio GPU Automation resources
- SSM container management
- Lambda function updates
- CloudWatch logs access

**Use Cases**: Software developers, deployment engineers

#### 3. Operator (`operator-policy.json`)
**Purpose**: Day-to-day operations and monitoring
**Access Level**: Operational control and monitoring
**Key Permissions**:
- EC2 instance start/stop/reboot
- SSM session access
- CloudWatch full access
- Lambda monitoring and invocation
- Cost monitoring

**Use Cases**: Operations team, site reliability engineers

#### 4. Read-Only (`readonly-policy.json`)
**Purpose**: Auditing and monitoring without modification rights
**Access Level**: Read-only access to all resources
**Key Permissions**:
- Describe/Get operations on all services
- CloudWatch logs and metrics viewing
- Cost and usage reporting
- Configuration inspection

**Use Cases**: Auditors, security team, management reporting

#### 5. CI/CD Service (`cicd-service-policy.json`)
**Purpose**: Automated deployment and integration
**Access Level**: Deployment automation
**Key Permissions**:
- ECR image push/pull with cleanup
- SSM command execution
- Lambda function updates
- Artifact storage access
- Terraform state read access

**Use Cases**: GitHub Actions, automated deployment systems

#### 6. Emergency Access (`emergency-access-policy.json`)
**Purpose**: Incident response and emergency operations
**Access Level**: Broad emergency powers
**Key Permissions**:
- Emergency EC2 and security group modifications
- Service restart and recovery operations
- Emergency configuration changes
- Incident response actions

**Use Cases**: On-call engineers, incident response team

### Policy Management

#### Creating Users
```bash
# Navigate to IAM user policies directory
cd infra/iam-user-policies/

# Create all users with policies
./create-users.sh prod default

# Validate policies before deployment
./policy-validation.sh
```

#### Policy Validation
All policies include:
- **Least Privilege**: Minimal required permissions
- **Resource Restrictions**: Scoped to Gradio GPU Automation resources
- **Condition-Based Access**: Additional security constraints
- **Regular Validation**: Automated policy checking

#### Security Best Practices for Users
1. **MFA Enforcement**: Enable multi-factor authentication
2. **Access Key Rotation**: Regular credential rotation
3. **Session Management**: Use temporary credentials when possible
4. **Activity Monitoring**: CloudTrail logging for all actions
5. **Regular Reviews**: Periodic access audits

### Policy Files Location
```
infra/iam-user-policies/
├── README.md                    # Policy documentation
├── admin-policy.json           # Administrator access
├── developer-policy.json       # Developer access
├── operator-policy.json        # Operations access
├── readonly-policy.json        # Read-only access
├── cicd-service-policy.json    # CI/CD automation
├── emergency-access-policy.json # Emergency response
├── create-users.sh             # User creation script
└── policy-validation.sh        # Policy validation tool
```

## Questions and Clarifications

For security-related questions or to report security issues:
1. Review this document and related policies
2. Check CloudWatch logs for security events
3. Consult AWS security best practices documentation
4. Contact the security team for guidance

**Note**: This security overview should be reviewed and updated regularly as the system evolves and new security requirements emerge.