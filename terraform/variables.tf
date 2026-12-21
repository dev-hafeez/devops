variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name prefix for all resources."
  type        = string
  default     = "devops-semester-project"
}

variable "environment" {
  description = "Environment name used in tags (e.g. dev, demo, prod)."
  type        = string
  default     = "dev"
}

variable "app_instance_type" {
  description = "EC2 type for the app/CI server (Minikube + Jenkins + SonarQube). Default m7i-flex.large (2 vCPU / 8 GiB) is free-tier eligible on the new credit-based AWS Free Tier. WARNING: legacy free-tier accounts only allow t2/t3.micro, which cannot run this stack; usage draws down credits, so stop instances when not demoing. Use t3.xlarge if credits/budget allow."
  type        = string
  default     = "m7i-flex.large"
}

variable "monitoring_instance_type" {
  description = "EC2 type for the separate monitoring server (Prometheus + Grafana)."
  type        = string
  default     = "t3.small"
}

variable "enable_monitoring_instance" {
  description = "Create the separate monitoring EC2. Set false to save cost and run monitoring in the Minikube monitoring namespace instead."
  type        = bool
  default     = true
}

variable "enable_ecs" {
  description = "Also create the optional ECS (Fargate) cluster, task definitions and services. Default false: ECS + Fargate tasks cost extra money on top of the EC2 instances."
  type        = bool
  default     = false
}

variable "ssh_public_key" {
  description = "Public key material (contents of ~/.ssh/id_ed25519.pub). If set, Terraform creates a key pair from it. Leave empty to use key_name instead."
  type        = string
  default     = ""
}

variable "key_name" {
  description = "Name of an existing EC2 key pair to use. Ignored if ssh_public_key is set. Leave both empty only if you will use SSM Session Manager instead of SSH."
  type        = string
  default     = ""
}

variable "allowed_ssh_cidr" {
  description = "CIDR allowed to SSH (port 22). WARNING: the 0.0.0.0/0 default is open to the whole internet — restrict it to your own IP, e.g. \"203.0.113.10/32\", before applying."
  type        = string
  default     = "0.0.0.0/0"

  validation {
    condition     = can(cidrhost(var.allowed_ssh_cidr, 0))
    error_message = "allowed_ssh_cidr must be a valid CIDR block, e.g. 203.0.113.10/32."
  }
}

variable "root_volume_size" {
  description = "Root EBS volume size (GiB, gp3, encrypted) for the app/CI instance. Docker images, Minikube, Jenkins and SonarQube need the headroom."
  type        = number
  default     = 40
}

variable "monitoring_root_volume_size" {
  description = "Root EBS volume size (GiB, gp3, encrypted) for the monitoring instance."
  type        = number
  default     = 20
}

variable "dockerhub_username" {
  description = "Docker Hub username that owns the devops-frontend / devops-backend images (used by the optional ECS task definitions). Replace the placeholder."
  type        = string
  default     = "your-dockerhub-username"
}

variable "image_tag" {
  description = "Image tag used by the optional ECS task definitions."
  type        = string
  default     = "latest"
}
