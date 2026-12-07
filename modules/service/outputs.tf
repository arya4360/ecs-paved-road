output "url" {
  description = "Public URL of the service."
  value       = "https://${local.fqdn}"
}

output "service_name" {
  description = "ECS service name."
  value       = aws_ecs_service.this.name
}

output "service_arn" {
  description = "ECS service ARN (used to scope the parker Lambda's IAM policy)."
  value       = aws_ecs_service.this.id
}

output "task_role_arn" {
  description = "Task role ARN. Attach extra permissions here."
  value       = aws_iam_role.task.arn
}

output "log_group_name" {
  description = "CloudWatch log group."
  value       = aws_cloudwatch_log_group.this.name
}

output "target_group_arn" {
  description = "Target group ARN."
  value       = aws_lb_target_group.this.arn
}
