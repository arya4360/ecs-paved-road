# 0001. A YAML file is the interface for service teams

Status: accepted

## Context
Most service teams want "a container behind HTTPS with logs" and do not want
to learn ECS, ALB listener rules or IAM trust policies to get it. Giving them
raw Terraform modules means every team writes its own glue, and every copy
drifts.

## Decision
A team describes services in `services.yaml`. The root module reads it with
`yamldecode` and runs `for_each` over the entries. The fields are the small
set that differs between services (image, port, size, hostname, parking,
tags). Everything else is a platform default.

## Consequences
- Adding a service is a ten-line pull request that a non-Terraform reviewer can read.
- Validation lives in module variables, so a bad entry fails at `plan` with a
  message aimed at the service team. `tests/test_services_yaml.py` runs the
  same rules in CI so examples fail in seconds.
- Anything the YAML cannot express needs a platform change. That is the point:
  the escape hatch is to use `modules/service` directly, not to grow the YAML.
