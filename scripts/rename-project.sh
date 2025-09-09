#!/bin/bash

# Script to rename project from "gradio-gpu-automation" to "gradio-gpu-automation"
# This script updates all references throughout the codebase

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

print_status() {
    echo -e "${BLUE}[$(date '+%H:%M:%S')] $1${NC}"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

# Configuration
OLD_NAME="gradio-gpu-automation"
NEW_NAME="gradio-gpu-automation"
NEW_NAME_SHORT="gga"

echo -e "${BLUE}🔄 Renaming project from '$OLD_NAME' to '$NEW_NAME'${NC}"
echo "=================================================="
echo ""

# Function to replace text in file
replace_in_file() {
    local file=$1
    local old_text=$2
    local new_text=$3
    
    if [ -f "$file" ]; then
        if grep -q "$old_text" "$file" 2>/dev/null; then
            sed -i.bak "s/$old_text/$new_text/g" "$file" 2>/dev/null || \
            sed -i '' "s/$old_text/$new_text/g" "$file" 2>/dev/null || \
            perl -pi -e "s/$old_text/$new_text/g" "$file" 2>/dev/null
            
            if [ $? -eq 0 ]; then
                print_success "Updated: $file"
                # Remove backup file if created
                [ -f "$file.bak" ] && rm "$file.bak"
            else
                print_warning "Failed to update: $file"
            fi
        fi
    fi
}

# Function to replace multiple patterns in file
replace_multiple_in_file() {
    local file=$1
    
    if [ ! -f "$file" ]; then
        return
    fi
    
    local updated=false
    
    # Replace various forms of the old name
    if grep -q "gradio-gpu-automation" "$file" 2>/dev/null; then
        replace_in_file "$file" "gradio-gpu-automation" "gradio-gpu-automation"
        updated=true
    fi
    
    if grep -q "Gradio GPU Automation" "$file" 2>/dev/null; then
        replace_in_file "$file" "Gradio GPU Automation" "Gradio GPU Automation"
        updated=true
    fi
    
    if grep -q "GRADIO_GPU_AUTOMATION" "$file" 2>/dev/null; then
        replace_in_file "$file" "GRADIO_GPU_AUTOMATION" "GRADIO_GPU_AUTOMATION"
        updated=true
    fi
    
    # Update repository names
    if grep -q "gradio-gpu-automation-automation" "$file" 2>/dev/null; then
        replace_in_file "$file" "gradio-gpu-automation-automation" "gradio-gpu-automation"
        updated=true
    fi
    
    # Update ECR repository names
    if grep -q "gradio-gpu-automation-frontend" "$file" 2>/dev/null; then
        replace_in_file "$file" "gradio-gpu-automation-frontend" "gradio-gpu-frontend"
        updated=true
    fi
    
    if grep -q "gradio-gpu-automation-gpu" "$file" 2>/dev/null; then
        replace_in_file "$file" "gradio-gpu-automation-gpu" "gradio-gpu-backend"
        updated=true
    fi
    
    if [ "$updated" = true ]; then
        print_success "Updated: $file"
    fi
}

print_status "Updating configuration files..."

# Update main configuration files
replace_multiple_in_file "README.md"
replace_multiple_in_file "DEPLOY.md"
replace_multiple_in_file "SECURITY.md"
replace_multiple_in_file "OPERATIONS.md"
replace_multiple_in_file "CONTRIBUTING.md"
replace_multiple_in_file "PROJECT_SUMMARY.md"
replace_multiple_in_file "cost_estimate.csv"

print_status "Updating infrastructure files..."

# Update Terraform files
find infra -name "*.tf" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find infra -name "*.json" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find infra -name "*.tpl" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find infra -name "*.hcl" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find infra -name "*.example" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

print_status "Updating application files..."

# Update application files
find app -name "*.py" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find app -name "*.txt" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find app -name "Dockerfile*" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

print_status "Updating CI/CD files..."

# Update GitHub Actions
find .github -name "*.yml" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find .github -name "*.yaml" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

print_status "Updating scripts..."

# Update scripts
find scripts -name "*.sh" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

print_status "Updating IAM policies..."

# Update IAM policy files
find infra/iam-user-policies -name "*.json" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find infra/iam-user-policies -name "*.sh" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find infra/iam-user-policies -name "*.md" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

print_status "Updating Lambda files..."

# Update Lambda files
find infra/modules/api_lambda -name "*.py" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

find infra/modules/api_lambda -name "*.yaml" -type f | while read -r file; do
    replace_multiple_in_file "$file"
done

echo ""
print_success "Project rename completed!"
echo ""

echo "📋 Summary of changes:"
echo "  • Project name: gradio-gpu-automation → gradio-gpu-automation"
echo "  • Display name: Gradio GPU Automation → Gradio GPU Automation"
echo "  • ECR repos: gradio-gpu-automation-frontend → gradio-gpu-frontend"
echo "  • ECR repos: gradio-gpu-automation-gpu → gradio-gpu-backend"
echo "  • All configuration files updated"
echo "  • All infrastructure code updated"
echo "  • All application code updated"
echo "  • All documentation updated"
echo ""

echo "🔧 Next steps:"
echo "  1. Review the changes with 'git diff'"
echo "  2. Test the configuration with 'terraform plan'"
echo "  3. Update any external references (GitHub repo name, etc.)"
echo "  4. Update CI/CD secrets if needed"
echo "  5. Commit the changes"
echo ""

print_success "Rename operation completed successfully! 🎉"