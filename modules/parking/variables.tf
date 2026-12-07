variable "name" {
  description = "Prefix for the Lambda, its roles and schedules."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.name))
    error_message = "name must be 2-31 chars of lowercase letters, digits and hyphens."
  }
}

variable "environment" {
  description = "Environment of the parked services. Parking prod is refused."
  type        = string

  validation {
    condition     = contains(["dev", "staging"], var.environment)
    error_message = "Parking is for non-prod only: environment must be dev or staging."
  }
}

variable "cluster_arn" {
  description = "ECS cluster the services run in."
  type        = string
}

variable "services" {
  description = "Services to park, keyed by service name. stop/start are EventBridge Scheduler expressions, e.g. cron(0 20 ? * MON-FRI *); timezone is an IANA name, e.g. Asia/Kolkata."
  type = map(object({
    service_arn = string
    stop        = string
    start       = string
    timezone    = string
  }))

  validation {
    condition = alltrue(flatten([
      for s in values(var.services) : [
        can(regex("^(cron|rate|at)\\(.+\\)$", s.stop)),
        can(regex("^(cron|rate|at)\\(.+\\)$", s.start)),
      ]
    ]))
    error_message = "stop and start must be EventBridge Scheduler expressions: cron(...), rate(...) or at(...)."
  }
}

variable "log_retention_days" {
  description = "Retention for the parker Lambda's logs."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags for parking resources. Must include owner, team, env and cost_center."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["owner", "team", "env", "cost_center"] : length(trimspace(lookup(var.tags, k, ""))) > 0])
    error_message = "tags must include non-empty owner, team, env and cost_center."
  }
}
