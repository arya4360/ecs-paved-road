# Plan-only tests with a mocked AWS provider: no credentials, no cost.
mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
}

variables {
  name                  = "hello"
  image                 = "public.ecr.aws/nginx/nginx:1.27"
  container_port        = 80
  cluster_arn           = "arn:aws:ecs:ap-south-1:000000000000:cluster/paved-test"
  vpc_id                = "vpc-0123456789abcdef0"
  subnet_ids            = ["subnet-0bbbbbbbbbbbbbbb1"]
  alb_security_group_id = "sg-0123456789abcdef0"
  listener_arn          = "arn:aws:elasticloadbalancing:ap-south-1:000000000000:listener/app/paved-test/x/y"
  alb_dns_name          = "paved-test.example.com"
  alb_zone_id           = "Z0000000000000"
  zone_id               = "Z1111111111111"
  zone_name             = "example.com"
  tags = {
    owner       = "alice@example.com"
    team        = "payments"
    env         = "dev"
    cost_center = "cc-1001"
  }
}

run "size_preset_and_naming" {
  command = plan

  variables {
    size = "medium"
  }

  assert {
    condition     = aws_ecs_task_definition.this.cpu == "512" && aws_ecs_task_definition.this.memory == "1024"
    error_message = "medium should be 0.5 vCPU / 1 GB"
  }

  assert {
    condition     = aws_route53_record.this.name == "hello.example.com"
    error_message = "hostname should default to the service name"
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.name == "/ecs/dev/hello" && aws_cloudwatch_log_group.this.retention_in_days == 30
    error_message = "log group name or retention is wrong"
  }

  assert {
    condition     = aws_ecs_service.this.tags["cost_center"] == "cc-1001"
    error_message = "required tags must reach the service"
  }
}

run "missing_cost_tag_is_rejected" {
  command = plan

  variables {
    tags = { owner = "alice@example.com", team = "payments", env = "dev" }
  }

  expect_failures = [var.tags]
}

run "latest_image_is_rejected" {
  command = plan

  variables {
    image = "public.ecr.aws/nginx/nginx:latest"
  }

  expect_failures = [var.image]
}

run "unknown_size_is_rejected" {
  command = plan

  variables {
    size = "xlarge"
  }

  expect_failures = [var.size]
}

run "spot_in_prod_is_rejected" {
  command = plan

  variables {
    use_spot = true
    tags     = { owner = "alice@example.com", team = "payments", env = "prod", cost_center = "cc-1001" }
  }

  expect_failures = [aws_ecs_service.this]
}
