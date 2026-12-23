terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.70"
    }
  }

  # State lưu cục bộ (infra/terraform.tfstate, đã nằm trong .gitignore).
  # Chỉ một người (người giữ tài khoản AWS) chạy apply để tránh hai state khác nhau.
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
    }
  }
}
