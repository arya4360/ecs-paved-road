variable "name" {
  description = "Service name. Also the default hostname label, so it must be unique per environment."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,22}[a-z0-9]$", var.name))
    error_message = "name must be 2-24 chars of lowercase letters, digits and hyphens."
  }
}

variable "image" {
  description = "Container image, pinned to a tag or digest."
  type        = string

  validation {
    # A tag is ":<something without a slash>" at the end; "host:5000/app" has no tag.
    condition     = strcontains(var.image, "@sha256:") || (can(regex(":[^/]+$", var.image)) && !endswith(var.image, ":latest"))
    error_message = "image must be pinned to an explicit tag (not :latest) or a digest."
  }
}

variable "container_port" {
  description = "Port the container listens on."
  type        = number
  default     = 8080
}

variable "size" {
  description = "Size preset: small (0.25 vCPU / 0.5 GB), medium (0.5 vCPU / 1 GB), large (1 vCPU / 2 GB)."
  type        = string
  default     = "small"

  validation {
    condition     = contains(["small", "medium", "large"], var.size)
    error_message = "size must be small, medium or large."
  }
}

variable "desired_count" {
  description = "Initial task count. Terraform sets it at creation only; see docs/decisions/0003."
  type        = number
  default     = 1

  validation {
    condition     = var.desired_count >= 0 && var.desired_count <= 20
    error_message = "desired_count must be between 0 and 20."
  }
}

variable "use_spot" {
  description = "Run on FARGATE_SPOT. Refused for env = prod."
  type        = bool
  default     = false
}

variable "cpu_architecture" {
  description = "X86_64 or ARM64. ARM64 is ~20% cheaper if your image supports it."
  type        = string
  default     = "X86_64"

  validation {
    condition     = contains(["X86_64", "ARM64"], var.cpu_architecture)
    error_message = "cpu_architecture must be X86_64 or ARM64."
  }
}

variable "environment_variables" {
  description = "Plain environment variables for the container. Do not put secrets here."
  type        = map(string)
  default     = {}
}

variable "task_role_policy_arns" {
  description = "Managed policy ARNs to attach to the task role (what the app itself may call)."
  type        = list(string)
  default     = []
}

variable "health_check_path" {
  description = "HTTP path the target group health check hits."
  type        = string
  default     = "/"
}

variable "hostname" {
  description = "Hostname label under the zone. Defaults to the service name."
  type        = string
  default     = null
}

variable "path_patterns" {
  description = "Path patterns routed to this service on its hostname."
  type        = list(string)
  default     = ["/*"]
}

variable "priority" {
  description = "Listener rule priority. Null lets AWS pick the next free one; see docs/decisions/0002."
  type        = number
  default     = null
}

variable "log_retention_days" {
  description = "CloudWatch log retention."
  type        = number
  default     = 30

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.log_retention_days)
    error_message = "log_retention_days must be a value CloudWatch Logs accepts (e.g. 7, 14, 30, 90, 365)."
  }
}

variable "parking_enabled" {
  description = "Marks the service as parkable. The schedules themselves live in modules/parking."
  type        = bool
  default     = false
}

# --- Platform wiring (normally passed straight from modules/platform outputs) ---

variable "cluster_arn" {
  description = "ECS cluster ARN."
  type        = string
}

variable "vpc_id" {
  description = "VPC for the task security group and target group."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets for tasks."
  type        = list(string)
}

variable "alb_security_group_id" {
  description = "Security group of the shared ALB."
  type        = string
}

variable "listener_arn" {
  description = "HTTPS listener on the shared ALB."
  type        = string
}

variable "alb_dns_name" {
  description = "Shared ALB DNS name (alias target)."
  type        = string
}

variable "alb_zone_id" {
  description = "Shared ALB hosted zone ID (alias target)."
  type        = string
}

variable "zone_id" {
  description = "Route 53 zone ID for the service record."
  type        = string
}

variable "zone_name" {
  description = "Route 53 zone name, e.g. example.com."
  type        = string
}

variable "tags" {
  description = "Required: owner, team, env, cost_center. Applied to every resource the module creates."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["owner", "team", "env", "cost_center"] : length(trimspace(lookup(var.tags, k, ""))) > 0])
    error_message = "tags must include non-empty owner, team, env and cost_center. Untagged services cannot be costed, so they are not allowed."
  }

  validation {
    condition     = contains(["dev", "staging", "prod"], lookup(var.tags, "env", ""))
    error_message = "tags.env must be one of dev, staging, prod."
  }
}
