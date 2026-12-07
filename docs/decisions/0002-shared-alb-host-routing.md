# 0002. One shared ALB per environment, host-header routing

Status: accepted

## Context
An ALB costs roughly USD 16-20 per month before traffic. One per service adds
up quickly in non-prod, where most services are small.

## Decision
Each environment has one ALB with one HTTPS listener. Each service adds a
target group and a listener rule matching `host-header = <name>.<zone>`.
Unmatched requests get a fixed 404.

Listener rule priority is optional. Host-header rules for different hosts do
not overlap, so their order does not matter and AWS can assign the next free
priority. When a team needs path-based rules on one host, it sets explicit
priorities, and teams own a band (payments 100-199, search 200-299, ...)
so separate states never collide.

## Consequences
- An ALB supports 100 rules per listener (soft limit): fine for tens of
  services, not for hundreds. Past that, shard by team.
- A bad listener change by the platform affects every service. The platform
  stack is therefore separate and owned by the platform team (see 0004).
- Service names double as hostnames, so they must be unique per environment.
