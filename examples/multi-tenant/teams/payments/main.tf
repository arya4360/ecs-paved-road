# payments team stack: own state, own blast radius, shared ALB and cluster.
terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.40, < 7.0"
    }
  }

  backend "s3" {
    bucket       = "example-tfstate-bucket"
    key          = "dev/teams/payments/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "ap-south-1"
}

module "paved_road" {
  source = "../../../.."

  create_platform    = false
  platform_name      = "paved-dev"
  stack_name         = "payments"
  services_file      = "${path.module}/services.yaml"
  environment        = "dev"
  hosted_zone_name   = "example.com"
  vpc_id             = "vpc-0123456789abcdef0"
  private_subnet_ids = ["subnet-0bbbbbbbbbbbbbbb1", "subnet-0bbbbbbbbbbbbbbb2"]

  budgets = {
    payments = { limit_usd = 300, notify = ["payments-leads@example.com"] }
  }
}

output "service_urls" {
  description = "Public URL per service."
  value       = module.paved_road.service_urls
}
