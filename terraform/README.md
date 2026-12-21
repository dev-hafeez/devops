# Terraform — AWS infrastructure

Provisions:

- **App/CI EC2** (default `m7i-flex.large`, 2 vCPU / 8 GiB) — Minikube
  (frontend/backend/PostgreSQL) + Jenkins + SonarQube.
- **Monitoring EC2** (default `t3.small`, disable with
  `enable_monitoring_instance = false`) — Prometheus + Grafana, separate
  from CI/CD.
- VPC `10.0.0.0/16`, one public subnet, internet gateway, security groups,
  IAM instance profile (ECR pull), and ECR repositories
  `devops-frontend` / `devops-backend` (scan-on-push, keep last 10 images)
  as an alternative registry — **Docker Hub is the primary registry**.
- Optional **ECS/Fargate** cluster + services behind `enable_ecs`
  (default `false`).

Terraform only bootstraps the hosts with python3; **Ansible installs and
configures everything else** (see `../ansible/`).

## ⚠️ Cost / free-tier warning

- `m7i-flex.large` is free-tier eligible on the **new credit-based AWS
  Free Tier**. **Legacy free-tier accounts only allow `t2/t3.micro`, which
  cannot run this stack** (Minikube + Jenkins + SonarQube need ~8 GiB).
- Even on the credit-based tier, **usage draws down your credits** —
  instances, EBS volumes, public IPs and data transfer all count.
- **Stop the instances when not demoing** (EC2 console → Instance state →
  Stop instance), and start them again before a demo. Note: public IPs
  change on stop/start unless you attach an Elastic IP, so update the
  Ansible inventory afterwards.
- `enable_ecs = true` adds Fargate task charges on top of EC2 — leave it
  off unless you are specifically demoing ECS.
- Run `terraform destroy` when the project is finished.

## Prerequisites

- Terraform >= 1.5
- AWS credentials configured locally (`aws configure` or environment
  variables) — **never put access keys in `.tf` / `.tfvars` files**.
- An SSH key pair: `ssh-keygen -t ed25519` if you don't have one.

## Usage

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # edit: SSH key, allowed_ssh_cidr
terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
```

After apply, outputs give you the public IPs, URLs (app `:30080`,
Jenkins `:8081`, SonarQube `:9000`, Grafana `:3000`, Prometheus `:9090`),
ECR repository URLs, and ready-to-paste SSH commands. Put the IPs into
`ansible/inventory.ini` (see `../ansible/README.md`).

```bash
terraform output
terraform destroy   # tear everything down when done
```

## Security notes

- `allowed_ssh_cidr` defaults to `0.0.0.0/0` as a placeholder —
  **restrict it to your own IP (`/32`) in `terraform.tfvars`**.
- Backend port 4000 is not public: only the monitoring security group can
  reach it (Prometheus `/metrics` scraping). PostgreSQL 5432 is never
  exposed outside the cluster.
- IMDSv2 is required, root volumes are encrypted gp3.
- No credentials or account IDs are stored in this code.

## State

Local state by default. Do not commit `terraform.tfstate*` (gitignore it).
An optional S3 + DynamoDB remote backend is sketched, commented out, in
`versions.tf`.

## Key variables

| Variable | Default | Notes |
|----------|---------|-------|
| `aws_region` | `us-east-1` | |
| `app_instance_type` | `m7i-flex.large` | free-tier eligible (new tier); `t3.xlarge` if budget allows |
| `monitoring_instance_type` | `t3.small` | |
| `enable_monitoring_instance` | `true` | set `false` to save credits |
| `enable_ecs` | `false` | extra cost |
| `allowed_ssh_cidr` | `0.0.0.0/0` | **restrict before applying** |
| `ssh_public_key` / `key_name` | `""` | provide one of them |
| `root_volume_size` | `40` GiB | gp3, encrypted |
| `dockerhub_username` | `your-dockerhub-username` | placeholder, replace |
