output "cluster_name" {
  description = "ECS cluster name."
  value       = var.name
}

output "cluster_arn" {
  description = "ECS cluster ARN."
  value       = var.create ? aws_ecs_cluster.this[0].arn : data.aws_ecs_cluster.this[0].arn
}

output "alb_arn" {
  description = "Shared ALB ARN."
  value       = var.create ? aws_lb.this[0].arn : data.aws_lb.this[0].arn
}

output "alb_dns_name" {
  description = "Shared ALB DNS name."
  value       = var.create ? aws_lb.this[0].dns_name : data.aws_lb.this[0].dns_name
}

output "alb_zone_id" {
  description = "Hosted zone ID of the ALB (for alias records)."
  value       = var.create ? aws_lb.this[0].zone_id : data.aws_lb.this[0].zone_id
}

output "alb_security_group_id" {
  description = "Security group attached to the ALB. Task security groups allow ingress from it."
  value       = var.create ? aws_security_group.alb[0].id : data.aws_security_group.alb[0].id
}

output "https_listener_arn" {
  description = "HTTPS listener that services attach host-header rules to."
  value       = var.create ? aws_lb_listener.https[0].arn : data.aws_lb_listener.https[0].arn
}

output "zone_id" {
  description = "Route 53 zone ID for service records."
  value       = data.aws_route53_zone.this.zone_id
}

output "zone_name" {
  description = "Route 53 zone name, without the trailing dot."
  value       = trimsuffix(data.aws_route53_zone.this.name, ".")
}
