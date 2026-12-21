# =============================================================================
# DevOps semester project infrastructure
#
#   - ONE app/CI EC2 (default m7i-flex.large, 2 vCPU / 8 GiB — free-tier
#     eligible on the new credit-based AWS Free Tier) running Minikube
#     (frontend/backend/db) + Jenkins + SonarQube via Docker Compose.
#   - ONE smaller monitoring EC2 (default t3.small, can be disabled with
#     enable_monitoring_instance=false) for Prometheus + Grafana, kept
#     separate from CI/CD.
#   - ECR repositories as an alternative registry (Docker Hub is primary).
#   - Optional ECS/Fargate behind enable_ecs (default false, extra cost).
#
# WARNING: legacy free-tier accounts only allow t2/t3.micro, which cannot
# run this stack. Usage draws down AWS credits — stop the instances when
# not demoing (see README.md).
#
# Terraform only bootstraps the hosts (python3 for Ansible); Ansible does
# the rest (Docker, Minikube, app, CI, monitoring).
# =============================================================================

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  # Use a Terraform-created key pair if a public key was given, else an
  # existing key pair name, else none (SSM Session Manager only).
  key_name = var.ssh_public_key != "" ? aws_key_pair.this[0].key_name : (var.key_name != "" ? var.key_name : null)

  # Minimal bootstrap ONLY: make the host Ansible-ready. Everything else
  # (Docker, Minikube, Jenkins, ...) is installed by Ansible playbooks.
  user_data = <<-EOT
    #!/bin/bash
    set -eux
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y python3 python3-apt curl ca-certificates
  EOT
}

# --- AMI: latest Ubuntu 24.04 LTS from Canonical ------------------------------
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

# --- Networking: VPC + one public subnet -------------------------------------
resource "aws_vpc" "this" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${local.name_prefix}-vpc" }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = { Name = "${local.name_prefix}-public" }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name_prefix}-igw" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = { Name = "${local.name_prefix}-public-rt" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# --- Security groups ----------------------------------------------------------
resource "aws_security_group" "app" {
  name        = "${local.name_prefix}-app-sg"
  description = "App/CI server: SSH, frontend NodePort, Jenkins, SonarQube"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "SSH (restrict allowed_ssh_cidr to your IP!)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  ingress {
    description = "Frontend via Minikube NodePort 30080 (public app entry point)"
    from_port   = 30080
    to_port     = 30080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Frontend via Docker Compose on host port 8080 (compose deploy mode)"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Jenkins UI (host port 8081)"
    from_port   = 8081
    to_port     = 8081
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SonarQube UI (host port 9000)"
    from_port   = 9000
    to_port     = 9000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Backend port 4000 is deliberately NOT opened to the internet: the
  # frontend proxies /api internally. It is opened only to the monitoring
  # security group so the separate Prometheus host can scrape /metrics.
  ingress {
    description     = "Backend /metrics NodePort scrape from monitoring server only"
    from_port       = 30400
    to_port         = 30400
    protocol        = "tcp"
    security_groups = [aws_security_group.monitoring.id]
  }

  egress {
    description = "All outbound (apt, Docker Hub, GitHub, ...)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name_prefix}-app-sg" }
}

resource "aws_security_group" "monitoring" {
  name        = "${local.name_prefix}-monitoring-sg"
  description = "Monitoring server: SSH, Grafana, Prometheus, node-exporter"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "SSH (restrict allowed_ssh_cidr to your IP!)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  ingress {
    description = "Grafana UI (host port 3000)"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Prometheus UI (host port 9090)"
    from_port   = 9090
    to_port     = 9090
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "node-exporter metrics (host port 9100, optional scrape target)"
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.this.cidr_block] # VPC-internal only
  }

  egress {
    description = "All outbound (apt, Docker Hub, scraping the app server, ...)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name_prefix}-monitoring-sg" }
}

# --- IAM: instance profile with ECR pull access -------------------------------
resource "aws_iam_role" "ec2" {
  name = "${local.name_prefix}-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecr_readonly" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${local.name_prefix}-ec2-profile"
  role = aws_iam_role.ec2.name
}

# --- Key pair (only if a public key was supplied) -----------------------------
resource "aws_key_pair" "this" {
  count      = var.ssh_public_key != "" ? 1 : 0
  key_name   = "${local.name_prefix}-key"
  public_key = var.ssh_public_key
}

# --- ECR repositories (alternative registry; Docker Hub is primary) ----------
resource "aws_ecr_repository" "frontend" {
  name                 = "devops-frontend"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = { Name = "devops-frontend" }
}

resource "aws_ecr_repository" "backend" {
  name                 = "devops-backend"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = { Name = "devops-backend" }
}

resource "aws_ecr_lifecycle_policy" "frontend" {
  repository = aws_ecr_repository.frontend.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep only the last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

resource "aws_ecr_lifecycle_policy" "backend" {
  repository = aws_ecr_repository.backend.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep only the last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

# --- EC2: app/CI server --------------------------------------------------------
resource "aws_instance" "app" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.app_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.app.id]
  key_name               = local.key_name
  iam_instance_profile   = aws_iam_instance_profile.ec2.name
  user_data              = local.user_data

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2 only
  }

  root_block_device {
    volume_size = var.root_volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${local.name_prefix}-app"
    Role = "app-ci"
  }
}

# --- EC2: monitoring server (separate from CI/CD, can be disabled) ------------
resource "aws_instance" "monitoring" {
  count = var.enable_monitoring_instance ? 1 : 0

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.monitoring_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.monitoring.id]
  key_name               = local.key_name
  iam_instance_profile   = aws_iam_instance_profile.ec2.name
  user_data              = local.user_data

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2 only
  }

  root_block_device {
    volume_size = var.monitoring_root_volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${local.name_prefix}-monitoring"
    Role = "monitoring"
  }
}

# =============================================================================
# Optional ECS (Fargate) — enable_ecs, default false.
# Minimal-but-real: cluster, log groups, task definitions, services with
# public IPs in the public subnet (no ALB, to keep cost/complexity down —
# reach tasks via their public IP; add an ALB for a stable DNS name).
# NOTE: Fargate tasks bill per vCPU/GB-hour on top of the EC2 instances and
# draw down credits; the backend task also needs a reachable PostgreSQL
# (DATABASE_URL below points at the db service name, which only resolves
# inside Kubernetes/Compose — point it at a real DB, e.g. RDS, before use).
# =============================================================================
resource "aws_ecs_cluster" "this" {
  count = var.enable_ecs ? 1 : 0
  name  = "${local.name_prefix}-cluster"
}

resource "aws_cloudwatch_log_group" "frontend" {
  count             = var.enable_ecs ? 1 : 0
  name              = "/ecs/${local.name_prefix}/frontend"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "backend" {
  count             = var.enable_ecs ? 1 : 0
  name              = "/ecs/${local.name_prefix}/backend"
  retention_in_days = 7
}

resource "aws_iam_role" "ecs_execution" {
  count = var.enable_ecs ? 1 : 0
  name  = "${local.name_prefix}-ecs-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  count      = var.enable_ecs ? 1 : 0
  role       = aws_iam_role.ecs_execution[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_security_group" "ecs" {
  count       = var.enable_ecs ? 1 : 0
  name        = "${local.name_prefix}-ecs-sg"
  description = "ECS tasks: frontend 8080 public, backend 4000 VPC-internal"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "Frontend HTTP"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Backend API (VPC-internal only)"
    from_port   = 4000
    to_port     = 4000
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.this.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_ecs_task_definition" "frontend" {
  count                    = var.enable_ecs ? 1 : 0
  family                   = "${local.name_prefix}-frontend"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_execution[0].arn

  container_definitions = jsonencode([{
    name      = "frontend"
    image     = "${var.dockerhub_username}/devops-frontend:${var.image_tag}"
    essential = true
    portMappings = [{
      containerPort = 8080
      hostPort      = 8080
      protocol      = "tcp"
    }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.frontend[0].name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])
}

resource "aws_ecs_task_definition" "backend" {
  count                    = var.enable_ecs ? 1 : 0
  family                   = "${local.name_prefix}-backend"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_execution[0].arn

  container_definitions = jsonencode([{
    name      = "backend"
    image     = "${var.dockerhub_username}/devops-backend:${var.image_tag}"
    essential = true
    portMappings = [{
      containerPort = 4000
      hostPort      = 4000
      protocol      = "tcp"
    }]
    environment = [
      { name = "PORT", value = "4000" },
      { name = "POSTGRES_DB", value = "taskdb" },
      { name = "POSTGRES_USER", value = "taskuser" },
      { name = "DEMO_USER_EMAIL", value = "demo@example.com" },
      # Placeholder: replace with a real, reachable database URL (and move
      # secrets to SSM Parameter Store / Secrets Manager) before enabling.
      { name = "DATABASE_URL", value = "postgres://taskuser:CHANGE_ME@db:5432/taskdb" },
      { name = "JWT_SECRET", value = "CHANGE_ME_long_random_jwt_secret" },
      { name = "DEMO_USER_PASSWORD", value = "demo1234" },
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.backend[0].name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])
}

resource "aws_ecs_service" "frontend" {
  count           = var.enable_ecs ? 1 : 0
  name            = "${local.name_prefix}-frontend"
  cluster         = aws_ecs_cluster.this[0].id
  task_definition = aws_ecs_task_definition.frontend[0].arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = [aws_subnet.public.id]
    security_groups  = [aws_security_group.ecs[0].id]
    assign_public_ip = true # no ALB/NAT: task gets a public IP directly
  }
}

resource "aws_ecs_service" "backend" {
  count           = var.enable_ecs ? 1 : 0
  name            = "${local.name_prefix}-backend"
  cluster         = aws_ecs_cluster.this[0].id
  task_definition = aws_ecs_task_definition.backend[0].arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = [aws_subnet.public.id]
    security_groups  = [aws_security_group.ecs[0].id]
    assign_public_ip = true
  }
}
