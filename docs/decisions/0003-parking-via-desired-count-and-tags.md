# 0003. Parking sets desiredCount to 0 and keeps state in a service tag

Status: accepted

## Context
Non-prod services are used during working hours. A service up 08:00-20:00 on weekdays is
needed for 60 of 168 hours a week; the other ~64% of its Fargate bill buys nothing.

## Decision
EventBridge Scheduler (it supports time zones, plain EventBridge rules are UTC
only) invokes a Lambda with `park` or `unpark` for a service. `park` writes
the current desiredCount into the tag `paved-road:parked-desired-count`, then
sets desiredCount to 0. `unpark` restores the count and removes the tag.

Terraform ignores `desired_count` and that one tag on `aws_ecs_service`, so an
apply during the night does not wake a parked service.

Guards: the `parking` module refuses `environment = prod`, and the Lambda
refuses any service tagged `env=prod`, so a mis-scheduled prod service is
not stopped.

## Consequences
- No DynamoDB table or SSM parameter to run; the state lives on the thing it describes.
- `desired_count` in YAML applies at creation only. Changing it later means
  using the console/CLI or adding Application Auto Scaling (v0.2).
- The ALB, NAT and log costs remain while parked; parking saves Fargate compute only.
- Someone can unpark early by invoking the Lambda by hand with `{"action": "unpark", ...}`.
