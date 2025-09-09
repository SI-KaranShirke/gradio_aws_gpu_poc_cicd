# Project Brief for Gradio GPU Automation: Full Automation — Gradio Frontend + On-Demand GPU (Terraform + CI/CD)

**Goal:** Provide Gradio GPU Automation with a complete, unambiguous specification and deliverable checklist so they can implement a fully automated, reproducible infrastructure and CI/CD pipeline that provisions:

- An **always-on t3.nano EC2** instance hosting a **Gradio UI (frontend)**
- An **on-demand GPU EC2** instance (e.g., `g4dn.xlarge`) that is **stopped by default** and **starts on API request**, performs GPU inference, and **auto-stops after 30 minutes of inactivity**
- All infrastructure defined and reproducible via **Terraform** (remote state in S3 + locks in DynamoDB)
- Docker images stored in **ECR** for frontend and GPU backend
- Automation for starting/stopping GPU via **API Gateway + Lambda** and a **DynamoDB** table to track `last_access_ts`
- CI/CD (GitHub Actions) that builds images, pushes to ECR, and can trigger instance container restarts via **SSM/Run Command** or CodeDeploy

---

## Audience & Acceptance
This document is intended for Gradio GPU Automation's engineering team (DevOps / SRE / Cloud Engineers). Deliverables must be production-lean and include: Terraform code, Dockerfiles, Lambda code, systemd/user_data templates, Github Actions workflows, and a README with deployment and verification steps.

**Acceptance Criteria** (must be met for final handoff):
1. `terraform apply` must reliably provision the full stack in a specified AWS account and region.
2. t3.nano instance should automatically run the frontend container on boot and be reachable via Elastic IP / Route53.
3. GPU instance must be `stopped` after `terraform apply` and start when API `POST /start` is invoked; after 30 minutes of inactivity it should stop automatically.
4. Frontend must be able to reach GPU backend via private IP (or ALB) once it's running and perform inference.
5. CI/CD must build & push Docker images to ECR with immutable `sha` tag and a `latest` tag; after pushing, an action must be able to trigger a frontend container restart using SSM.
6. IAM policies must follow least-privilege principle. Document all provided ARNs & policies.
7. Provide test scripts and a smoke-test runbook demonstrating end-to-end flow.

---

## High-Level Architecture

1. **VPC**
   - 2 Public subnets (AZ A, AZ B)
   - 2 Private subnets (future use)
   - NAT Gateway optional
2. **EC2**
   - `frontend` (t3.nano, always-on) — runs Docker container `frontend-image`, Elastic IP attached
   - `gpu` (g4dn.xlarge or configurable) — stopped by default, runs Docker container `gpu-image` with access to GPU
3. **ECR** — two repositories: `frontend`, `gpu`
4. **API Gateway (HTTP API)** — exposes `/start`, `/status`, `/touch` endpoints
5. **Lambda (Python / boto3)**
   - `gpu_control` — start/status/stop helper integrated with API Gateway
   - `gpu_idle_check` — scheduled (CloudWatch) to stop the GPU instance when idle
6. **DynamoDB** — table `gpu-last-access` with PK `resource` and attribute `last_access_ts`
7. **CloudWatch** — logs, metrics, scheduled rule for idle check
8. **SSM** — used to run container restart commands on the frontend instance from CI
9. **CI/CD (GitHub Actions)** — build + push images, optionally trigger SSM or CodeDeploy

---

## Deliverables (Files & Directories)
Courier will produce a repo with the following structure (exact file contents required):

```
infra/
  README.md
  versions.tf
  providers.tf
  variables.tf
  terraform.tfvars.example
  backend.hcl
  main.tf
  outputs.tf
  modules/
    vpc/
      main.tf
      variables.tf
      outputs.tf
    security/
      main.tf
      variables.tf
      outputs.tf
    ecr/
      main.tf
    iam/
      main.tf
      policies/
        lambda_ec2_policy.json
        ec2_ecr_policy.json
    ec2_frontend/
      main.tf
      variables.tf
      user_data.tpl
      systemd/gradio.service.tpl
    ec2_gpu/
      main.tf
      variables.tf
      user_data.tpl
    api_lambda/
      main.tf
      variables.tf
      lambda_start_stop.py
      lambda_idle_check.py
      openapi.yaml
    dynamodb/
      main.tf
    ci_integration/
      outputs.tf
.github/workflows/
  build_and_push.yml
  terraform.yml
app/
  frontend/
    Dockerfile.frontend
    src/
      app.py  (minimal Gradio app that calls GPU endpoint)
  gpu/
    Dockerfile.gpu
    src/
      server.py  (fastapi simple inference demo)
scripts/
  smoke_test.sh
  wait_for_gpu.sh
README.md
CONTRIBUTING.md
SECURITY.md
```

**Important**: All `main.tf` files must be well-documented with comments, and all sensitive values must be read from Terraform variables or GitHub Secrets. The repo must include `terraform.tfvars.example` with placeholders.

---

## Terraform specifics & variable list
Provide top-level variables with sensible defaults and descriptions. Key variables (non-exhaustive):

- `project` (string)
- `aws_region` (string) default `ap-south-1`
- `frontend_instance_type` default `t3.nano`
- `gpu_instance_type` default `g4dn.xlarge` (configurable)
- `gpu_ami_id` (string) AMI with NVIDIA drivers (or use DLAMI provided by AWS)
- `ssh_key_name` (string)
- `ecr_frontend_repo_name`, `ecr_gpu_repo_name`
- `gpu_root_volume_gb` default `100`
- `frontend_root_volume_gb` default `30`
- `idle_minutes` default `30`
- `elastic_ip_frontend` (bool)
- `vpc_cidr` default `10.20.0.0/16`

**Backend**: Use `backend.hcl` for S3 & DynamoDB locking config. Provide instructions to create S3 bucket + DynamoDB table before `terraform init` or automate creation with a small bootstrap script.

---

## IAM & Least Privilege
Include explicit inline JSON policy documents and explain why each permission is needed.

Minimum roles/policies:

1. **Lambda Role** (`gpu_control_lambda_role`)
   - `ec2:DescribeInstances`, `ec2:StartInstances`, `ec2:StopInstances`, `ec2:DescribeInstanceStatus` for specific `Resource` ARN of the GPU instance
   - `dynamodb:PutItem`, `GetItem`, `UpdateItem` on the DynamoDB table
   - `logs:CreateLogGroup`, `logs:CreateLogStream`, `logs:PutLogEvents` for CloudWatch

2. **Lambda Idle Checker Role** (similar read & stop permission)

3. **EC2 Instance Profile (Frontend & GPU)**
   - `AmazonEC2ContainerRegistryReadOnly` (or narrowly scoped policy to pull from created ECR repos)
   - `AmazonSSMManagedInstanceCore` for SSM Run Command (optional)

4. **CI Role (GitHub Actions)**
   - The GitHub Actions runner will assume an OIDC role in the account with permission to `ecr:PutImage`, `ecr:InitiateLayerUpload`, `ssm:SendCommand` (for restart), `s3:PutObject` for Terraform state bootstrap if needed, and `iam:PassRole` only when necessary.

Document exact ARNs and a minimal policy JSON for each.

---

## Docker Images & App Contracts
Two images with crisp contracts:

### Frontend image (`frontend`) - responsibilities
- Runs a Gradio UI on port `7860` or configurable
- Exposes a config environment variable `GPU_API_BASE` (e.g., `http://10.20.1.12:8080`)
- Provides a simple health route (`/health`) that returns 200
- On startup, it should not fail hard if GPU backend is unreachable (show a friendly message in UI)

**Dockerfile.frontend** must be small (based on `python:3.10-slim`), install `gradio`, `requests`, and run `app.py`.

### GPU image (`gpu`) - responsibilities
- Serve an inference API (FastAPI or Flask) on port `8080`
- Offer `/health` and `/infer` endpoints (sample: simple math or mock ML model)
- Must be runnable with `--gpus all` (or using NVIDIA runtime) when host supports GPUs

**Dockerfile.gpu** should be documented to indicate whether it requires host drivers or will run on DLAMI that already includes them. Prefer building a lightweight image that depends on host drivers rather than shipping large CUDA libs inside image.

---

## User data, systemd & startup behavior
User data templates must:
- Install Docker (and NVIDIA toolkit for GPU instance if not using DLAMI)
- Login to ECR (using instance profile) and pull the appropriate tag
- Start the container with restart policy and expose the correct ports
- Provide a systemd unit that restarts container on reboot/failure
- Tag logs to `/var/log/<app>` and forward to CloudWatch (optional)

Provide `user_data.tpl` with template variables for ECR repo URL, image tag, region, and port.

---

## API & Lambda behavior (detailed)
**API endpoints (HTTP API)**
- `GET /status` — returns GPU instance state: `pending | running | stopping | stopped` along with private IP if `running`.
- `POST /start` — touch DynamoDB `last_access_ts`, start instance if `stopped`, return `starting` or `already running`.
- `POST /touch` — update `last_access_ts` (called by frontend before/after inference or proxied by Lambda authorizer).

**Lambda `gpu_control`** steps for `/start`:
1. Put `last_access_ts = now` in DynamoDB table.
2. Describe GPU instance; if `stopped` → call `start_instances` and return `starting`.
3. If `running`, return `running` and private IP.

**Lambda `gpu_idle_check`** scheduled every 5 minutes:
1. Fetch `last_access_ts` from DynamoDB.
2. If `now - last_access_ts > idle_minutes`, describe instance and if `running`, call `stop_instances`.
3. Log actions to CloudWatch.

Security: restrict Lambda's `ec2:StartInstances`/`StopInstances` to the specific instance ARN.

---

## CI/CD (GitHub Actions) — detailed workflow
**Workflow A: build_and_push.yml**
- Trigger: push to `main` or PR merge
- Steps:
  1. Checkout
  2. Set up AWS credentials (OIDC)
  3. Login to ECR
  4. Build `frontend` image -> tag `sha` and `latest` -> push
  5. Build `gpu` image -> tag `sha` and `latest` -> push
  6. (Optional) Call SSM Run Command to `docker pull` + `docker rm/re-run` frontend container to pickup new `latest` tag
  7. Create GitHub release or output artifact with image digests

**Workflow B: terraform.yml**
- Trigger: manual or push to `main`
- Steps:
  1. Checkout
  2. Configure AWS credentials via OIDC
  3. Terraform init (use backend.hcl)
  4. Terraform plan & apply (protected to run only on main or with approval)

Provide sample YAMLs with variables and secrets references.

---

## Testing & Verification
Provide `scripts/smoke_test.sh` that:
1. Calls `GET /status` on API Gateway (expect `stopped` initially)
2. Calls `POST /start` -> polls `/status` until `running` and private IP returned
3. Calls frontend `GET /health` via frontend EIP
4. Calls GPU `GET /health` via private IP from frontend host (via SSH/SSM) or via ALB
5. Calls `/infer?x=5` and verifies expected result
6. Waits 35 minutes and verifies `GET /status` returns `stopped`

Additionally provide unit tests for Lambda code (pytest) and a small integration test that can be run with `pytest --integration` using real AWS creds (optional).

---

## Security & Networking
- Ensure GPU instance is **not** publicly accessible; open port 8080 only to frontend VPC CIDR or to an internal ALB.
- Use **Security Groups** to restrict SSH to admin IP ranges only.
- Use **SSM Session Manager** instead of SSH for instance access if possible.
- Store secrets (if any) in **Secrets Manager** or **SSM Parameter Store (SecureString)**; do not bake secrets into AMIs or Docker images.
- Enable **CloudTrail** for the account and ensure CloudWatch Logs are forwarded to a central log group.

---

## Cost Estimate (monthly rough)
- t3.nano (always-on): ~$3–5
- EBS gp3 (30 GB root): ~$2.4
- GPU g4dn.xlarge (on-demand): ~$0.6–1.0 per hour (bill only when running)
- ECR storage & transfer: minimal (~$1–$5) depending on image size & pulls
- Lambda & API Gateway: trivial for low QPS (~$1–$10)
- DynamoDB: minimal (PayPerRequest)

Provide a spreadsheet (CSV) with configurable assumptions for region, hours of GPU usage per month, and EBS sizes.

---

## Observability & Logging
- CloudWatch logs for Lambdas
- Container logs to CloudWatch (configure `awslogs` driver in Docker run) or use CloudWatch agent
- Optional: Export metrics to a Prometheus stack or use CloudWatch Container Insights
- Provide dashboards: GPU instance uptime, Lambda errors, API latencies, DynamoDB read/write counts

---

## Handoff & Documentation
Gradio GPU Automation must deliver:
- A GitHub repo with the structure above and working code
- `README.md` with step-by-step `bootstrap`, `deploy`, `test`, `destroy` commands
- `DEPLOY.md` including Terraform backend creation steps (S3 + DynamoDB lock table), and required GitHub Secrets
- `SECURITY.md` enumerating IAM roles and why each permission exists
- `OPERATIONS.md` runbook for common tasks (restart frontend container, update GPU AMI, change idle timeout)
- A short demo video (5–8 minutes) showing: provision, start GPU, run inference, auto-stop
- A cost estimate CSV and a short bill-of-materials

---

## Timeline & Milestones (suggested)
- **Day 0–2**: Environment bootstrap + Terraform skeleton + VPC & ECR modules
- **Day 3–5**: EC2 modules (frontend + gpu) + user_data templates + simple Docker images
- **Day 6–7**: Lambda + API Gateway + DynamoDB automation + idle checker
- **Day 8–10**: CI/CD GitHub Actions, SSM integration, ECR pushes
- **Day 11–12**: Integration testing, smoke tests, docs
- **Day 13–14**: Handover, demo, videos

Adjust timeline based on Gradio GPU Automation’s team velocity.

---

## Optional Enhancements (stretch goals)
- Bake GPU AMI via Packer with models preloaded for ultra-fast startup
- Use ALB + internal target group for better routing and health checks
- Move frontend to ECS Fargate or App Runner for simpler management
- Add authentication via Cognito for user access to Gradio UI
- Persist model artifacts in a versioned S3 bucket; integrate with mlflow/model registry

---

## Contact & Clarifications
When Gradio GPU Automation starts, they should ask clarifying questions about:
- Preferred AWS Region
- Expected GPU model/framework (PyTorch TF) and whether they want preinstalled drivers or will use AWS DLAMI
- Domain name / TLS requirements
- Team's preferred approach for instance access (SSH vs SSM)

---

## Final Notes
This document is intended to be a strong contract between you and Gradio GPU Automation. Each deliverable is specific and testable. If you want, I can now:

1. Generate the complete Terraform files for each module listed (one or more at a time), or
2. Produce the full set of Dockerfiles and minimal app code for `frontend` and `gpu`, or
3. Write the GitHub Actions workflows and Lambda code files needed.

Tell me which of the above you want me to produce first and I will generate it directly into the repo structure described above.

