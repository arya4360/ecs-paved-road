# Scale-to-zero for non-prod: EventBridge Scheduler invokes a small Lambda
# that sets desiredCount to 0 (park) and back to what it was (unpark).
# The previous count is stored as a tag on the ECS service, so there is no
# state store to run.

locals {
  function_name = "${var.name}-parker"
  cluster_name  = element(split("/", var.cluster_arn), 1)

  schedules = merge([
    for svc, cfg in var.services : {
      "${svc}-park"   = { service = svc, action = "park", expression = cfg.stop, timezone = cfg.timezone }
      "${svc}-unpark" = { service = svc, action = "unpark", expression = cfg.start, timezone = cfg.timezone }
    }
  ]...)
}

data "archive_file" "parker" {
  type        = "zip"
  source_file = "${path.module}/../../lambda/parker/src/parker.py"
  output_path = "${path.root}/.build/${local.function_name}.zip"
}

# ---------------------------------------------------------------------------
# Lambda
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "parker" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

data "aws_iam_policy_document" "assume_lambda" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "parker" {
  name               = local.function_name
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
  tags               = var.tags
}

# Least privilege: only the listed services, only the calls the Lambda makes.
data "aws_iam_policy_document" "parker" {
  statement {
    sid       = "ScaleListedServices"
    actions   = ["ecs:DescribeServices", "ecs:UpdateService", "ecs:ListTagsForResource", "ecs:TagResource", "ecs:UntagResource"]
    resources = [for s in values(var.services) : s.service_arn]
  }

  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.parker.arn}:*"]
  }
}

resource "aws_iam_role_policy" "parker" {
  name   = "scale-listed-services"
  role   = aws_iam_role.parker.id
  policy = data.aws_iam_policy_document.parker.json
}

resource "aws_lambda_function" "parker" {
  function_name                  = local.function_name
  description                    = "Parks/unparks ${var.environment} ECS services on a schedule"
  role                           = aws_iam_role.parker.arn
  runtime                        = "python3.12"
  handler                        = "parker.handler"
  architectures                  = ["arm64"]
  filename                       = data.archive_file.parker.output_path
  source_code_hash               = data.archive_file.parker.output_base64sha256
  timeout                        = 60
  memory_size                    = 128
  reserved_concurrent_executions = 2

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.parker.name
  }

  tracing_config {
    mode = "PassThrough"
  }

  tags = var.tags
}

# ---------------------------------------------------------------------------
# Schedules
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "assume_scheduler" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name               = "${local.function_name}-scheduler"
  assume_role_policy = data.aws_iam_policy_document.assume_scheduler.json
  tags               = var.tags
}

data "aws_iam_policy_document" "scheduler" {
  statement {
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.parker.arn]
  }
}

resource "aws_iam_role_policy" "scheduler" {
  name   = "invoke-parker"
  role   = aws_iam_role.scheduler.id
  policy = data.aws_iam_policy_document.scheduler.json
}

resource "aws_scheduler_schedule_group" "this" {
  name = var.name
  tags = var.tags
}

resource "aws_scheduler_schedule" "this" {
  for_each = local.schedules

  name                         = each.key
  group_name                   = aws_scheduler_schedule_group.this.name
  schedule_expression          = each.value.expression
  schedule_expression_timezone = each.value.timezone

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.parker.arn
    role_arn = aws_iam_role.scheduler.arn

    input = jsonencode({
      action   = each.value.action
      cluster  = local.cluster_name
      services = [each.value.service]
    })

    retry_policy {
      maximum_retry_attempts       = 2
      maximum_event_age_in_seconds = 3600
    }
  }
}
