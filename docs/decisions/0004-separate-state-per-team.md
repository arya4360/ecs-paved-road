# 0004. Separate Terraform state per team; the platform is found by name

Status: accepted

## Context
One state for every service means every team's plan locks every other team,
and one bad apply can touch all services.

## Decision
The platform (cluster, ALB, listener) is its own stack. Each team has its own
stack and state, with `create_platform = false`. In that mode
`modules/platform` finds the cluster, ALB, listener and ALB security group by
name with data sources instead of reading the platform's remote state.

## Consequences
- Team stacks do not need read access to the platform's state bucket.
- The platform name is a contract. Renaming it breaks every team stack.
- A team stack can still break the shared ALB in one way: a listener rule
  priority collision. The per-team priority bands in 0002 prevent that.
