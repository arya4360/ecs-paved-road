mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
}

mock_provider "archive" {}

variables {
  name        = "paved-test"
  environment = "dev"
  cluster_arn = "arn:aws:ecs:ap-south-1:000000000000:cluster/paved-test"
  services = {
    hello = {
      service_arn = "arn:aws:ecs:ap-south-1:000000000000:service/paved-test/hello"
      stop        = "cron(0 20 ? * MON-FRI *)"
      start       = "cron(0 8 ? * MON-FRI *)"
      timezone    = "Asia/Kolkata"
    }
  }
  tags = { owner = "platform@example.com", team = "platform", env = "dev", cost_center = "shared" }
}

run "two_schedules_per_service" {
  command = plan

  assert {
    condition     = length(aws_scheduler_schedule.this) == 2
    error_message = "expected a park and an unpark schedule"
  }

  assert {
    condition     = jsondecode(aws_scheduler_schedule.this["hello-park"].target[0].input).action == "park"
    error_message = "park schedule must send action = park"
  }

  assert {
    condition     = jsondecode(aws_scheduler_schedule.this["hello-unpark"].target[0].input).cluster == "paved-test"
    error_message = "cluster name should come from the cluster ARN"
  }

  assert {
    condition     = aws_scheduler_schedule.this["hello-park"].schedule_expression_timezone == "Asia/Kolkata"
    error_message = "time zone not passed through"
  }
}

run "prod_cannot_be_parked" {
  command = plan

  variables {
    environment = "prod"
  }

  expect_failures = [var.environment]
}

run "bad_schedule_expression_is_rejected" {
  command = plan

  variables {
    services = {
      hello = {
        service_arn = "arn:aws:ecs:ap-south-1:000000000000:service/paved-test/hello"
        stop        = "0 20 * * 1-5"
        start       = "cron(0 8 ? * MON-FRI *)"
        timezone    = "Asia/Kolkata"
      }
    }
  }

  expect_failures = [var.services]
}
