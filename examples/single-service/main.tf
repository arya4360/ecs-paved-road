# Smallest useful setup: create the platform and run one service.
terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.40, < 7.0"
    }
  }
}

provider "aws" {
  region = "ap-south-1"
}

module "paved_road" {
  source = "../.."

  services_file      = "${path.module}/services.yaml"
  environment        = "dev"
  platform_name      = "paved-dev"
  hosted_zone_name   = "example.com"
  vpc_id             = "vpc-0123456789abcdef0"
  public_subnet_ids  = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
  private_subnet_ids = ["subnet-0bbbbbbbbbbbbbbb1", "subnet-0bbbbbbbbbbbbbbb2"]

  # Example only. Keep true for real environments.
  alb_deletion_protection = false
}

output "service_urls" {
  description = "Public URL per service."
  value       = module.paved_road.service_urls
}
