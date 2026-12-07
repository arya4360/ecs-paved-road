# Shared platform: one ECS cluster and one internet-facing ALB per environment.
# With create = false the same module looks the platform up by name, so team
# stacks with their own state can attach services without reading remote state.

locals {
  alb_sg_name = "${var.name}-alb"
}

# ---------------------------------------------------------------------------
# Lookups (always)
# ---------------------------------------------------------------------------

data "aws_route53_zone" "this" {
  name         = var.hosted_zone_name
  private_zone = false
}

data "aws_acm_certificate" "wildcard" {
  count = var.create && var.certificate_arn == null ? 1 : 0

  domain      = "*.${var.hosted_zone_name}"
  statuses    = ["ISSUED"]
  most_recent = true
}

# ---------------------------------------------------------------------------
# Create mode
# ---------------------------------------------------------------------------

resource "aws_ecs_cluster" "this" {
  count = var.create ? 1 : 0

  name = var.name

  setting {
    name  = "containerInsights"
    value = var.container_insights ? "enabled" : "disabled"
  }

  tags = var.tags
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  count = var.create ? 1 : 0

  cluster_name       = aws_ecs_cluster.this[0].name
  capacity_providers = ["FARGATE", "FARGATE_SPOT"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

resource "aws_security_group" "alb" {
  count = var.create ? 1 : 0

  name        = local.alb_sg_name
  description = "Shared ALB for ${var.name}"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = local.alb_sg_name })

  lifecycle {
    precondition {
      condition     = var.vpc_id != null && length(var.public_subnet_ids) >= 2
      error_message = "create = true needs vpc_id and at least two public_subnet_ids."
    }
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb" {
  for_each = var.create ? { for pair in setproduct(var.ingress_cidrs, [80, 443]) : "${pair[0]}-${pair[1]}" => pair } : {}

  security_group_id = aws_security_group.alb[0].id
  description       = "HTTP(S) from allowed CIDRs"
  ip_protocol       = "tcp"
  cidr_ipv4         = each.value[0]
  from_port         = each.value[1]
  to_port           = each.value[1]
}

# Egress is limited to the VPC: the ALB only ever talks to tasks.
data "aws_vpc" "this" {
  count = var.create ? 1 : 0
  id    = var.vpc_id
}

resource "aws_vpc_security_group_egress_rule" "alb" {
  count = var.create ? 1 : 0

  security_group_id = aws_security_group.alb[0].id
  description       = "To tasks inside the VPC"
  ip_protocol       = "tcp"
  cidr_ipv4         = data.aws_vpc.this[0].cidr_block
  from_port         = 0
  to_port           = 65535
}

resource "aws_lb" "this" {
  count = var.create ? 1 : 0

  name                       = var.name
  load_balancer_type         = "application"
  internal                   = false
  security_groups            = [aws_security_group.alb[0].id]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true
  enable_deletion_protection = var.deletion_protection

  tags = var.tags
}

resource "aws_lb_listener" "https" {
  count = var.create ? 1 : 0

  load_balancer_arn = aws_lb.this[0].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = coalesce(var.certificate_arn, try(data.aws_acm_certificate.wildcard[0].arn, null))

  # Services add host-header rules; anything unmatched gets a plain 404.
  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "not found"
      status_code  = "404"
    }
  }

  tags = var.tags
}

resource "aws_lb_listener" "http_redirect" {
  count = var.create ? 1 : 0

  load_balancer_arn = aws_lb.this[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }

  tags = var.tags
}

resource "aws_ce_cost_allocation_tag" "this" {
  for_each = var.create && var.activate_cost_allocation_tags ? toset(["owner", "team", "env", "cost_center"]) : toset([])

  tag_key = each.value
  status  = "Active"
}

# ---------------------------------------------------------------------------
# Lookup mode
# ---------------------------------------------------------------------------

data "aws_ecs_cluster" "this" {
  count        = var.create ? 0 : 1
  cluster_name = var.name
}

data "aws_lb" "this" {
  count = var.create ? 0 : 1
  name  = var.name
}

data "aws_lb_listener" "https" {
  count             = var.create ? 0 : 1
  load_balancer_arn = data.aws_lb.this[0].arn
  port              = 443
}

data "aws_security_group" "alb" {
  count = var.create ? 0 : 1
  name  = local.alb_sg_name
}
