#!/usr/bin/env python3

import os
import re
import json
from pathlib import Path

def update_file_content(file_path, replacements):
    """Update file content with multiple replacements"""
    try:
        with open(file_path, 'r', encoding='utf-8') as f:
            content = f.read()
        
        original_content = content
        
        for old, new in replacements.items():
            content = content.replace(old, new)
        
        if content != original_content:
            with open(file_path, 'w', encoding='utf-8') as f:
                f.write(content)
            print(f"✅ Updated: {file_path}")
            return True
        return False
    except Exception as e:
        print(f"❌ Error updating {file_path}: {e}")
        return False

def main():
    # Define replacements
    replacements = {
        # Basic project name replacements
        'gradio-gpu-automation': 'gradio-gpu-automation',
        'Gradio GPU Automation': 'Gradio GPU Automation',
        'GRADIO_GPU_AUTOMATION': 'GRADIO_GPU_AUTOMATION',
        
        # Repository names
        'gradio-gpu-automation-automation': 'gradio-gpu-automation',
        'gradio-gpu-automation-frontend': 'gradio-gpu-frontend',
        'gradio-gpu-automation-gpu': 'gradio-gpu-backend',
        
        # Specific AWS resource patterns
        'gradio-gpu-automation-terraform-state': 'gradio-gpu-terraform-state',
        'gradio-gpu-automation-terraform-locks': 'gradio-gpu-terraform-locks',
        
        # Lambda function patterns
        'gradio-gpu-automation-prod-gpu-control': 'gradio-gpu-prod-gpu-control',
        'gradio-gpu-automation-prod-gpu-idle-check': 'gradio-gpu-prod-gpu-idle-check',
        
        # Log group patterns
        '/aws/lambda/gradio-gpu-automation-': '/aws/lambda/gradio-gpu-',
        '/aws/ec2/gradio-gpu-automation-': '/aws/ec2/gradio-gpu-',
        '/aws/apigateway/gradio-gpu-automation-': '/aws/apigateway/gradio-gpu-',
        
        # DynamoDB table patterns
        'gradio-gpu-automation-prod-gpu-access': 'gradio-gpu-prod-gpu-access',
        'table/gradio-gpu-automation-': 'table/gradio-gpu-',
        
        # Security group patterns
        'gradio-gpu-automation-prod-frontend-sg': 'gradio-gpu-prod-frontend-sg',
        'gradio-gpu-automation-prod-gpu-sg': 'gradio-gpu-prod-gpu-sg',
        'gradio-gpu-automation-prod-lambda-sg': 'gradio-gpu-prod-lambda-sg',
        
        # IAM role patterns
        'gradio-gpu-automation-prod-ec2-role': 'gradio-gpu-prod-ec2-role',
        'gradio-gpu-automation-prod-lambda-role': 'gradio-gpu-prod-lambda-role',
        'gradio-gpu-automation-prod-ci-role': 'gradio-gpu-prod-ci-role',
        
        # Policy patterns
        'gradio-gpu-automation-prod-ec2-ecr-policy': 'gradio-gpu-prod-ec2-ecr-policy',
        'gradio-gpu-automation-prod-lambda-ec2-policy': 'gradio-gpu-prod-lambda-ec2-policy',
        'gradio-gpu-automation-prod-ci-policy': 'gradio-gpu-prod-ci-policy',
        
        # CloudWatch Events patterns
        'gradio-gpu-automation-prod-gpu-idle': 'gradio-gpu-prod-gpu-idle',
        'rule/gradio-gpu-automation-': 'rule/gradio-gpu-',
        
        # ECR repository ARN patterns
        'repository/gradio-gpu-automation-frontend': 'repository/gradio-gpu-frontend',
        'repository/gradio-gpu-automation-gpu': 'repository/gradio-gpu-backend',
        
        # Function name patterns
        'function:gradio-gpu-automation-': 'function:gradio-gpu-',
        
        # Instance name patterns
        'gradio-gpu-automation-prod-frontend': 'gradio-gpu-prod-frontend',
        'gradio-gpu-automation-prod-gpu': 'gradio-gpu-prod-gpu',
        
        # Artifact patterns
        'gradio-gpu-automation-artifacts': 'gradio-gpu-artifacts',
        'gradio-gpu-automation-deployments': 'gradio-gpu-deployments',
        
        # Secrets Manager patterns
        'secret:gradio-gpu-automation/': 'secret:gradio-gpu/',
        'parameter/gradio-gpu-automation/': 'parameter/gradio-gpu/',
        
        # SNS patterns
        'sns:*:*:gradio-gpu-automation-': 'sns:*:*:gradio-gpu-',
        
        # CloudFormation patterns
        'stack/gradio-gpu-automation-': 'stack/gradio-gpu-',
        
        # Tag value patterns
        '"Project": "gradio-gpu-automation"': '"Project": "gradio-gpu-automation"',
        "'Project': 'gradio-gpu-automation'": "'Project': 'gradio-gpu-automation'",
        'Project=gradio-gpu-automation': 'Project=gradio-gpu-automation',
        'Project,Value="gradio-gpu-automation"': 'Project,Value="gradio-gpu-automation"',
    }
    
    # File patterns to update
    file_patterns = [
        '**/*.md',
        '**/*.tf',
        '**/*.json',
        '**/*.py',
        '**/*.sh',
        '**/*.yml',
        '**/*.yaml',
        '**/*.hcl',
        '**/*.tpl',
        '**/*.txt',
        '**/*.example',
        '**/Dockerfile*',
    ]
    
    # Directories to exclude
    exclude_dirs = {'.git', '__pycache__', '.terraform', 'node_modules', '.venv', 'venv'}
    
    updated_files = []
    
    print("🔄 Starting project rename from 'gradio-gpu-automation' to 'gradio-gpu-automation'")
    print("=" * 60)
    
    # Find all files to update
    all_files = set()
    for pattern in file_patterns:
        for file_path in Path('.').glob(pattern):
            if file_path.is_file():
                # Check if file is in excluded directory
                if not any(part in exclude_dirs for part in file_path.parts):
                    all_files.add(file_path)
    
    print(f"Found {len(all_files)} files to process")
    print()
    
    # Update each file
    for file_path in sorted(all_files):
        if update_file_content(file_path, replacements):
            updated_files.append(str(file_path))
    
    print()
    print("=" * 60)
    print(f"✅ Successfully updated {len(updated_files)} files")
    
    if updated_files:
        print("\nUpdated files:")
        for file_path in updated_files:
            print(f"  • {file_path}")
    
    print("\n🎉 Project rename completed successfully!")
    print("\n📋 Summary of changes:")
    print("  • Project name: gradio-gpu-automation → gradio-gpu-automation")
    print("  • Display name: Gradio GPU Automation → Gradio GPU Automation")
    print("  • ECR repos: gradio-gpu-automation-frontend → gradio-gpu-frontend")
    print("  • ECR repos: gradio-gpu-automation-gpu → gradio-gpu-backend")
    print("  • All AWS resource names updated")
    print("  • All configuration files updated")
    
    print("\n🔧 Next steps:")
    print("  1. Review changes with: git diff")
    print("  2. Test configuration: cd infra && terraform plan")
    print("  3. Update external references (GitHub repo name, etc.)")
    print("  4. Update CI/CD secrets if needed")
    print("  5. Commit changes: git add . && git commit -m 'Rename project to gradio-gpu-automation'")

if __name__ == "__main__":
    main()