# End-to-end plan of the root stack from a YAML file, with AWS mocked.
mock_provider "aws" {
  mock_resource "aws_ecs_cluster" {
    defaults = { arn = "arn:aws:ecs:ap-south-1:000000000000:cluster/paved-test" }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }

  mock_data "aws_vpc" {
    defaults = { cidr_block = "10.0.0.0/16" }
  }

  mock_data "aws_route53_zone" {
    defaults = { name = "example.com.", zone_id = "Z1111111111111" }
  }
}

mock_provider "archive" {}

variables {
  services_file      = "tests/fixtures/two-services.yaml"
  environment        = "dev"
  platform_name      = "paved-test"
  hosted_zone_name   = "example.com"
  vpc_id             = "vpc-0123456789abcdef0"
  public_subnet_ids  = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
  private_subnet_ids = ["subnet-0bbbbbbbbbbbbbbb1", "subnet-0bbbbbbbbbbbbbbb2"]
  certificate_arn    = "arn:aws:acm:ap-south-1:000000000000:certificate/placeholder"
  budgets            = { payments = { limit_usd = 200, notify = ["payments-leads@example.com"] } }
}

run "yaml_drives_services_parking_and_budgets" {
  command = plan

  assert {
    condition     = toset(keys(module.service)) == toset(["hello", "orders"])
    error_message = "one module.service per YAML entry"
  }

  assert {
    condition     = output.parked_services == tolist(["hello"])
    error_message = "only services with parking.enabled get schedules"
  }

  assert {
    condition     = length(module.parking) == 1
    error_message = "parking module should exist when a service is parked"
  }

  assert {
    condition     = output.service_urls["orders"] == "https://orders.example.com"
    error_message = "URL should be <name>.<zone>"
  }

  assert {
    condition     = one([for f in aws_budgets_budget.team["payments"].cost_filter : f.values if f.name == "TagKeyValue"]) == tolist(["user:team$payments"])
    error_message = "budget must filter on the team tag"
  }
}

# Refusing parking in prod is tested in modules/parking/tests: expect_failures
# cannot point at a nested module's variable.
