# 0005. Cost tags are required, enforced at plan time

Status: accepted

## Context
Cost reports are only as good as tagging. Tags added "later" never are.

## Decision
Every module has a `tags` variable whose validation requires non-empty
`owner`, `team`, `env` and `cost_center`, and `env` in {dev, staging, prod}.
`env` is set by the stack, never by YAML. On top of the tags:

- an AWS Budget per team, filtered on `user:team$<team>`;
- `scripts/cost_report.py`, monthly spend grouped by any tag, with untagged spend shown explicitly;
- optional activation of the four tags as cost allocation tags (payer account only).

## Consequences
- An untagged service cannot be planned, which is occasionally annoying and always cheaper than finding out at month end.
- Tags only cover resources this repo creates. Shared costs (NAT gateways,
  the ALB) are tagged `team = platform` and need an allocation rule outside
  AWS if you want to split them.
