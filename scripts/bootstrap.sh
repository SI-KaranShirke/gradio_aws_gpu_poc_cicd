#!/bin/bash

# Bootstrap script to create Terraform backend resources
# This script creates the S3 bucket and DynamoDB table needed for Terraform remote state

set -e

# Configuration
PROJECT="gradio-gpu-automation"
ENVIRONMENT="prod"
AWS_REGION="ap-south-1"
RANDOM_SUFFIX=$(openssl rand -hex 4)

# Resource names
BUCKET_NAME="${PROJECT}-terraform-state-${RANDOM_SUFFIX}"
DYNAMODB_TABLE="${PROJECT}-terraform-locks"

echo "🚀 Bootstrapping Terraform backend resources..."
echo "Region: $AWS_REGION"
echo "Bucket: $BUCKET_NAME"
echo "DynamoDB Table: $DYNAMODB_TABLE"

# Check if AWS CLI is configured
if ! aws sts get-caller-identity > /dev/null 2>&1; then
    echo "❌ AWS CLI not configured or no valid credentials found"
    echo "Please run 'aws configure' or set up your AWS credentials"
    exit 1
fi

echo "✅ AWS credentials verified"

# Create S3 bucket for Terraform state
echo "📦 Creating S3 bucket: $BUCKET_NAME"

if aws s3api head-bucket --bucket "$BUCKET_NAME" 2>/dev/null; then
    echo "⚠️  Bucket $BUCKET_NAME already exists"
else
    # Create bucket
    if [ "$AWS_REGION" = "us-east-1" ]; then
        aws s3api create-bucket --bucket "$BUCKET_NAME" --region "$AWS_REGION"
    else
        aws s3api create-bucket \
            --bucket "$BUCKET_NAME" \
            --region "$AWS_REGION" \
            --create-bucket-configuration LocationConstraint="$AWS_REGION"
    fi
    
    # Enable versioning
    aws s3api put-bucket-versioning \
        --bucket "$BUCKET_NAME" \
        --versioning-configuration Status=Enabled
    
    # Enable server-side encryption
    aws s3api put-bucket-encryption \
        --bucket "$BUCKET_NAME" \
        --server-side-encryption-configuration '{
            "Rules": [
                {
                    "ApplyServerSideEncryptionByDefault": {
                        "SSEAlgorithm": "AES256"
                    }
                }
            ]
        }'
    
    # Block public access
    aws s3api put-public-access-block \
        --bucket "$BUCKET_NAME" \
        --public-access-block-configuration \
        BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
    
    echo "✅ S3 bucket created and configured"
fi

# Create DynamoDB table for state locking
echo "🔒 Creating DynamoDB table: $DYNAMODB_TABLE"

if aws dynamodb describe-table --table-name "$DYNAMODB_TABLE" --region "$AWS_REGION" > /dev/null 2>&1; then
    echo "⚠️  DynamoDB table $DYNAMODB_TABLE already exists"
else
    aws dynamodb create-table \
        --table-name "$DYNAMODB_TABLE" \
        --attribute-definitions AttributeName=LockID,AttributeType=S \
        --key-schema AttributeName=LockID,KeyType=HASH \
        --billing-mode PAY_PER_REQUEST \
        --region "$AWS_REGION" \
        --tags Key=Project,Value="$PROJECT" Key=Environment,Value="$ENVIRONMENT"
    
    echo "⏳ Waiting for DynamoDB table to be active..."
    aws dynamodb wait table-exists --table-name "$DYNAMODB_TABLE" --region "$AWS_REGION"
    echo "✅ DynamoDB table created"
fi

# Update backend.hcl with the actual bucket name
BACKEND_FILE="infra/backend.hcl"
echo "📝 Updating $BACKEND_FILE with actual resource names..."

cat > "$BACKEND_FILE" << EOF
# Terraform backend configuration
bucket         = "$BUCKET_NAME"
key            = "$PROJECT/terraform.tfstate"
region         = "$AWS_REGION"
dynamodb_table = "$DYNAMODB_TABLE"
encrypt        = true
EOF

echo "✅ Backend configuration updated"

# Display summary
echo ""
echo "🎉 Bootstrap completed successfully!"
echo ""
echo "📋 Summary:"
echo "  S3 Bucket: $BUCKET_NAME"
echo "  DynamoDB Table: $DYNAMODB_TABLE"
echo "  Region: $AWS_REGION"
echo ""
echo "📝 Next steps:"
echo "  1. Copy and customize terraform.tfvars:"
echo "     cp infra/terraform.tfvars.example infra/terraform.tfvars"
echo ""
echo "  2. Initialize Terraform:"
echo "     cd infra && terraform init"
echo ""
echo "  3. Plan and apply:"
echo "     terraform plan && terraform apply"
echo ""

# Save configuration for reference
cat > "bootstrap-config.txt" << EOF
# Bootstrap Configuration
# Generated on: $(date)

S3_BUCKET=$BUCKET_NAME
DYNAMODB_TABLE=$DYNAMODB_TABLE
AWS_REGION=$AWS_REGION
PROJECT=$PROJECT
ENVIRONMENT=$ENVIRONMENT

# To destroy these resources later:
# aws s3 rb s3://$BUCKET_NAME --force
# aws dynamodb delete-table --table-name $DYNAMODB_TABLE --region $AWS_REGION
EOF

echo "💾 Configuration saved to bootstrap-config.txt"