# Contributing Guidelines

Thank you for your interest in contributing to the Gradio GPU Automation automation project! This document provides guidelines and procedures for contributing to the codebase.

## Table of Contents

1. [Getting Started](#getting-started)
2. [Development Setup](#development-setup)
3. [Code Standards](#code-standards)
4. [Testing Guidelines](#testing-guidelines)
5. [Submission Process](#submission-process)
6. [Review Process](#review-process)

## Getting Started

### Prerequisites

Before contributing, ensure you have:

- **AWS Account**: With appropriate permissions for testing
- **Terraform** >= 1.0
- **Docker** for building and testing containers
- **Python** 3.10+ for application development
- **Git** for version control
- **AWS CLI** configured with your credentials

### Repository Structure

```
├── infra/                  # Terraform infrastructure code
│   ├── modules/           # Reusable Terraform modules
│   └── *.tf              # Main Terraform configuration
├── app/                   # Application code
│   ├── frontend/          # Gradio frontend application
│   └── gpu/              # GPU backend application
├── .github/workflows/     # CI/CD pipelines
├── scripts/              # Utility scripts
└── docs/                 # Documentation
```

## Development Setup

### 1. Fork and Clone

```bash
# Fork the repository on GitHub, then clone your fork
git clone https://github.com/YOUR-USERNAME/gradio-gpu-automation-automation.git
cd gradio-gpu-automation-automation

# Add upstream remote
git remote add upstream https://github.com/ORIGINAL-OWNER/gradio-gpu-automation-automation.git
```

### 2. Create Development Environment

```bash
# Create a feature branch
git checkout -b feature/your-feature-name

# Set up Python virtual environment for local development
python -m venv venv
source venv/bin/activate  # On Windows: venv\Scripts\activate

# Install development dependencies
pip install -r app/frontend/requirements.txt
pip install -r app/gpu/requirements.txt
```

### 3. Configure Development Environment

```bash
# Copy example configuration
cp infra/terraform.tfvars.example infra/terraform.tfvars.dev

# Update with your development values
# Use different resource names to avoid conflicts
```

## Code Standards

### Terraform Code Standards

#### File Organization
- Use consistent file naming: `main.tf`, `variables.tf`, `outputs.tf`
- Group related resources in modules
- Use descriptive resource names

#### Formatting
```bash
# Format all Terraform files
terraform fmt -recursive infra/

# Validate configuration
terraform validate infra/
```

#### Documentation
- Add comments for complex logic
- Document all variables with descriptions
- Include examples in variable descriptions

#### Example:
```hcl
variable "instance_type" {
  description = "EC2 instance type for the frontend server"
  type        = string
  default     = "t3.nano"
  
  validation {
    condition     = can(regex("^t3\\.", var.instance_type))
    error_message = "Instance type must be from the t3 family."
  }
}
```

### Python Code Standards

#### Style Guide
- Follow **PEP 8** style guidelines
- Use **type hints** for function parameters and return values
- Maximum line length: 88 characters (Black formatter)

#### Formatting
```bash
# Install development tools
pip install black isort flake8 mypy

# Format code
black app/
isort app/

# Check style
flake8 app/
mypy app/
```

#### Example:
```python
from typing import Dict, Optional
import logging

logger = logging.getLogger(__name__)

def process_inference_request(
    text: str, 
    model_config: Optional[Dict[str, str]] = None
) -> Dict[str, str]:
    """
    Process an inference request with the given text.
    
    Args:
        text: Input text for inference
        model_config: Optional model configuration parameters
        
    Returns:
        Dictionary containing inference results
        
    Raises:
        ValueError: If text is empty or invalid
    """
    if not text.strip():
        raise ValueError("Input text cannot be empty")
    
    logger.info(f"Processing inference for text length: {len(text)}")
    # Implementation here
    return {"result": "processed"}
```

### Docker Standards

#### Dockerfile Best Practices
- Use specific base image tags (not `latest`)
- Minimize layers and image size
- Use multi-stage builds when appropriate
- Include health checks
- Run as non-root user when possible

#### Example:
```dockerfile
FROM python:3.10-slim

# Create non-root user
RUN useradd --create-home --shell /bin/bash app

# Set working directory
WORKDIR /app

# Copy requirements first for better caching
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application code
COPY src/ ./src/
RUN chown -R app:app /app

# Switch to non-root user
USER app

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:8000/health || exit 1

# Run application
CMD ["python", "src/app.py"]
```

## Testing Guidelines

### Infrastructure Testing

#### Terraform Testing
```bash
# Validate syntax
terraform validate infra/

# Check formatting
terraform fmt -check -recursive infra/

# Plan without applying
terraform plan infra/

# Use terraform-compliance for policy testing (optional)
terraform-compliance -f compliance-tests/ -p plan.json
```

#### Integration Testing
```bash
# Run smoke tests after deployment
./scripts/smoke_test.sh

# Test specific components
curl https://api-gateway-url/status
curl http://frontend-ip:7860/health
```

### Application Testing

#### Unit Tests
```python
# app/frontend/tests/test_app.py
import pytest
from src.app import process_inference_request

def test_process_inference_request():
    result = process_inference_request("test input")
    assert "result" in result
    assert result["result"] is not None

def test_empty_input_raises_error():
    with pytest.raises(ValueError):
        process_inference_request("")
```

#### Running Tests
```bash
# Install test dependencies
pip install pytest pytest-cov

# Run tests with coverage
pytest app/ --cov=app/ --cov-report=html

# Run specific test file
pytest app/frontend/tests/test_app.py -v
```

### Docker Testing

```bash
# Build and test images locally
docker build -t gradio-gpu-automation-frontend:test -f app/frontend/Dockerfile.frontend app/frontend/
docker run --rm -p 7860:7860 gradio-gpu-automation-frontend:test

# Test health endpoints
curl http://localhost:7860/health
```

## Submission Process

### 1. Pre-submission Checklist

- [ ] Code follows style guidelines
- [ ] All tests pass
- [ ] Documentation updated
- [ ] Terraform code formatted and validated
- [ ] Docker images build successfully
- [ ] No sensitive information in code

### 2. Commit Guidelines

#### Commit Message Format
```
type(scope): brief description

Detailed explanation of changes (if needed)

Fixes #issue-number
```

#### Types
- `feat`: New feature
- `fix`: Bug fix
- `docs`: Documentation changes
- `style`: Code style changes (formatting, etc.)
- `refactor`: Code refactoring
- `test`: Adding or updating tests
- `chore`: Maintenance tasks

#### Examples
```bash
git commit -m "feat(frontend): add GPU status indicator to UI"
git commit -m "fix(lambda): handle timeout errors in GPU control function"
git commit -m "docs(readme): update deployment instructions"
```

### 3. Pull Request Process

#### Before Creating PR
```bash
# Sync with upstream
git fetch upstream
git rebase upstream/main

# Run final checks
terraform fmt -check -recursive infra/
black --check app/
pytest app/
```

#### PR Description Template
```markdown
## Description
Brief description of changes

## Type of Change
- [ ] Bug fix
- [ ] New feature
- [ ] Documentation update
- [ ] Infrastructure change

## Testing
- [ ] Unit tests pass
- [ ] Integration tests pass
- [ ] Manual testing completed

## Checklist
- [ ] Code follows style guidelines
- [ ] Self-review completed
- [ ] Documentation updated
- [ ] No breaking changes (or documented)

## Screenshots (if applicable)
Add screenshots for UI changes
```

## Review Process

### Code Review Guidelines

#### For Reviewers
- Check code quality and adherence to standards
- Verify security best practices
- Test functionality when possible
- Provide constructive feedback
- Approve only when confident in changes

#### For Contributors
- Respond to feedback promptly
- Make requested changes
- Ask questions if feedback is unclear
- Update tests and documentation as needed

### Automated Checks

All PRs must pass:
- [ ] Terraform validation
- [ ] Code formatting checks
- [ ] Unit tests
- [ ] Security scans
- [ ] Docker image builds

### Merge Requirements

- [ ] At least one approval from maintainer
- [ ] All automated checks pass
- [ ] No merge conflicts
- [ ] Branch is up to date with main

## Development Workflow

### Feature Development

```bash
# 1. Create feature branch
git checkout -b feature/new-feature

# 2. Make changes
# ... develop your feature ...

# 3. Test locally
terraform plan infra/
pytest app/
./scripts/smoke_test.sh

# 4. Commit changes
git add .
git commit -m "feat: add new feature"

# 5. Push and create PR
git push origin feature/new-feature
# Create PR via GitHub UI
```

### Bug Fixes

```bash
# 1. Create bugfix branch
git checkout -b fix/issue-123

# 2. Fix the issue
# ... make necessary changes ...

# 3. Add tests for the fix
# ... write regression tests ...

# 4. Verify fix
pytest app/
./scripts/smoke_test.sh

# 5. Submit PR
git commit -m "fix: resolve issue with GPU timeout"
git push origin fix/issue-123
```

## Getting Help

### Resources
- **Documentation**: Check existing docs in the repository
- **Issues**: Search existing GitHub issues
- **Discussions**: Use GitHub Discussions for questions

### Contact
- **General Questions**: Create a GitHub Discussion
- **Bug Reports**: Create a GitHub Issue
- **Security Issues**: Email security@company.com

## Recognition

Contributors will be recognized in:
- Repository contributors list
- Release notes for significant contributions
- Annual contributor acknowledgments

Thank you for contributing to the Gradio GPU Automation automation project! 🚀