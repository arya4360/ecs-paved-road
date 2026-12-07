# services.yaml -> one module "service" per entry, on a shared platform.
# Defaults from the file's `defaults:` block apply unless a service overrides them.

locals {
  config   = yamldecode(file(var.services_file))
  defaults = try(local.config.defaults, {})

  services = {
    for s in try(local.config.services, []) : s.name => {
      image                 = s.image
      port                  = try(s.port, local.defaults.port, 8080)
      size                  = try(s.size, local.defaults.size, "small")
      desired_count         = try(s.desired_count, local.defaults.desired_count, 1)
      use_spot              = try(s.spot, local.defaults.spot, false)
      cpu_architecture      = try(s.cpu_architecture, local.defaults.cpu_architecture, "X86_64")
      hostname              = try(s.hostname, null)
      path_patterns         = try(s.path_patterns, ["/*"])
      priority              = try(s.priority, null)
      health_check_path     = try(s.health_check_path, local.defaults.health_check_path, "/")
      log_retention_days    = try(s.log_retention_days, local.defaults.log_retention_days, 30)
      environment_variables = { for k, v in try(s.environment, {}) : k => tostring(v) }
      task_role_policy_arns = try(s.task_role_policy_arns, [])

      parking = merge(
        { enabled = false, timezone = "UTC", stop = "cron(0 20 ? * MON-FRI *)", start = "cron(0 8 ? * MON-FRI *)" },
        try(local.defaults.parking, {}),
        try(s.parking, {}),
      )

      # env always comes from the stack, never from YAML, so it cannot drift.
      tags = merge(
        { for k, v in try(local.defaults.tags, {}) : k => tostring(v) },
        { for k, v in try(s.tags, {}) : k => tostring(v) },
        { env = var.environment },
      )
    }
  }

  parked = { for name, s in local.services : name => s if s.parking.enabled }
}

module "platform" {
  source = "./modules/platform"

  create              = var.create_platform
  name                = var.platform_name
  hosted_zone_name    = var.hosted_zone_name
  vpc_id              = var.vpc_id
  public_subnet_ids   = var.public_subnet_ids
  certificate_arn     = var.certificate_arn
  deletion_protection = var.alb_deletion_protection
  tags                = merge(var.platform_tags, { env = var.environment })
}

module "service" {
  source   = "./modules/service"
  for_each = local.services

  name                  = each.key
  image                 = each.value.image
  container_port        = each.value.port
  size                  = each.value.size
  desired_count         = each.value.desired_count
  use_spot              = each.value.use_spot
  cpu_architecture      = each.value.cpu_architecture
  hostname              = each.value.hostname
  path_patterns         = each.value.path_patterns
  priority              = each.value.priority
  health_check_path     = each.value.health_check_path
  log_retention_days    = each.value.log_retention_days
  environment_variables = each.value.environment_variables
  task_role_policy_arns = each.value.task_role_policy_arns
  parking_enabled       = each.value.parking.enabled
  tags                  = each.value.tags

  cluster_arn           = module.platform.cluster_arn
  vpc_id                = var.vpc_id
  subnet_ids            = var.private_subnet_ids
  alb_security_group_id = module.platform.alb_security_group_id
  listener_arn          = module.platform.https_listener_arn
  alb_dns_name          = module.platform.alb_dns_name
  alb_zone_id           = module.platform.alb_zone_id
  zone_id               = module.platform.zone_id
  zone_name             = module.platform.zone_name
}

module "parking" {
  source = "./modules/parking"
  count  = length(local.parked) > 0 ? 1 : 0

  name        = "${var.platform_name}-${var.stack_name}"
  environment = var.environment
  cluster_arn = module.platform.cluster_arn
  tags        = merge(var.platform_tags, { env = var.environment })

  services = {
    for name, s in local.parked : name => {
      service_arn = module.service[name].service_arn
      stop        = s.parking.stop
      start       = s.parking.start
      timezone    = s.parking.timezone
    }
  }
}
