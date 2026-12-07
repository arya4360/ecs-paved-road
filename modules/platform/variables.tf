variable "create" {
  description = "Create the shared platform (true) or look up one created by another state (false)."
  type        = bool
  default     = true
}

variable "name" {
  description = "Platform name. Used for the ECS cluster, the ALB and its security group."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,22}[a-z0-9]$", var.name))
    error_message = "name must be 3-24 chars of lowercase letters, digits and hyphens (ALB names are capped at 32)."
  }
}

variable "hosted_zone_name" {
  description = "Public Route 53 zone that service hostnames live under, e.g. example.com."
  type        = string
}

variable "vpc_id" {
  description = "VPC for the ALB. Required when create = true."
  type        = string
  default     = null
}

variable "public_subnet_ids" {
  description = "Public subnets for the ALB. Required when create = true."
  type        = list(string)
  default     = []
}

variable "certificate_arn" {
  description = "ACM certificate for the HTTPS listener. If null, an ISSUED wildcard certificate for *.<hosted_zone_name> is looked up."
  type        = string
  default     = null
}

variable "ingress_cidrs" {
  description = "CIDRs allowed to reach the ALB on 80/443."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "deletion_protection" {
  description = "ALB deletion protection. Leave on for anything you care about."
  type        = bool
  default     = true
}

variable "container_insights" {
  description = "Enable CloudWatch Container Insights on the cluster (adds cost per task)."
  type        = bool
  default     = false
}

variable "activate_cost_allocation_tags" {
  description = "Activate owner/team/env/cost_center as cost allocation tags. Only works from the payer (management) account."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags for platform resources. Must include owner, team, env and cost_center."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["owner", "team", "env", "cost_center"] : length(trimspace(lookup(var.tags, k, ""))) > 0])
    error_message = "tags must include non-empty owner, team, env and cost_center."
  }

  validation {
    condition     = contains(["dev", "staging", "prod"], lookup(var.tags, "env", ""))
    error_message = "tags.env must be one of dev, staging, prod."
  }
}
