terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Local state by default (fine for a semester project — but do NOT commit
  # terraform.tfstate, it can contain sensitive values).
  # For team/remote state, uncomment and create the bucket + lock table first:
  # backend "s3" {
  #   bucket         = "your-terraform-state-bucket"
  #   key            = "devops-semester-project/terraform.tfstate"
  #   region         = "us-east-1"
  #   dynamodb_table = "terraform-locks"
  #   encrypt        = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
