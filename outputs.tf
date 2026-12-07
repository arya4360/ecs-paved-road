output "service_urls" {
  description = "Public URL per service."
  value       = { for name, svc in module.service : name => svc.url }
}

output "parked_services" {
  description = "Services with a park/unpark schedule."
  value       = sort(keys(local.parked))
}

output "parker_function_name" {
  description = "Parker Lambda (null when nothing is parked)."
  value       = try(module.parking[0].function_name, null)
}

output "cluster_name" {
  description = "ECS cluster name."
  value       = module.platform.cluster_name
}

output "alb_dns_name" {
  description = "Shared ALB DNS name."
  value       = module.platform.alb_dns_name
}
