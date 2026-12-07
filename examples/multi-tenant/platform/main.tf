# Owned by the platform team. Creates the shared cluster + ALB once per
# environment. Team stacks find it by name; they never read this state.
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
    key          = "dev/platform/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "ap-south-1"
}

module "platform" {
  source = "../../../modules/platform"

  name              = "paved-dev"
  hosted_zone_name  = "example.com"
  vpc_id            = "vpc-0123456789abcdef0"
  public_subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]

  tags = {
    owner       = "platform-team@example.com"
    team        = "platform"
    env         = "dev"
    cost_center = "shared"
  }
}

output "https_listener_arn" {
  description = "Listener that team stacks attach rules to."
  value       = module.platform.https_listener_arn
}
