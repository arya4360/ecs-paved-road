variable "services_file" {
  description = "Path to the services YAML file (see services.example.yaml)."
  type        = string
}

variable "environment" {
  description = "Environment of this stack. Becomes the env tag on everything."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging, prod."
  }
}

variable "stack_name" {
  description = "Short name for this state, e.g. the team. Keeps parking resources unique when several stacks share a platform."
  type        = string
  default     = "main"
}

variable "platform_name" {
  description = "Name of the shared cluster and ALB."
  type        = string
}

variable "create_platform" {
  description = "true: this stack owns the cluster and ALB. false: look them up by platform_name (team stacks)."
  type        = bool
  default     = true
}

variable "hosted_zone_name" {
  description = "Public Route 53 zone for service hostnames, e.g. example.com."
  type        = string
}

variable "vpc_id" {
  description = "VPC that tasks (and the ALB, if created here) run in."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the ALB. Only used when create_platform = true."
  type        = list(string)
  default     = []
}

variable "private_subnet_ids" {
  description = "Private subnets for tasks. They need a NAT gateway or VPC endpoints to pull images."
  type        = list(string)
}

variable "certificate_arn" {
  description = "ACM certificate for the HTTPS listener. Null looks up *.<hosted_zone_name>."
  type        = string
  default     = null
}

variable "alb_deletion_protection" {
  description = "Deletion protection on the shared ALB."
  type        = bool
  default     = true
}

variable "platform_tags" {
  description = "Tags for platform-owned resources (ALB, cluster, parker). env is added automatically."
  type        = map(string)
  default = {
    owner       = "platform-team@example.com"
    team        = "platform"
    cost_center = "shared"
  }
}

variable "budgets" {
  description = "Monthly AWS Budgets keyed by team tag value, e.g. { payments = { limit_usd = 300, notify = [\"payments-leads@example.com\"] } }."
  type = map(object({
    limit_usd = number
    notify    = list(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for b in values(var.budgets) : b.limit_usd > 0 && length(b.notify) > 0])
    error_message = "Each budget needs limit_usd > 0 and at least one notify address."
  }
}
