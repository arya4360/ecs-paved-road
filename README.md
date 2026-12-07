# ecs-paved-road

**One YAML entry per service → a tagged, costed, HTTPS ECS Fargate service on a shared ALB, with non-prod parked outside working hours.**

A small, opinionated platform layer for teams that run containers on AWS ECS
and want every service to come out the same way: routed, logged, least-privilege,
tagged for cost, and cheap when nobody is using it.

> Status: v0.1. CI runs `terraform fmt`/`validate`, tflint, checkov,
> `terraform test` (plan-only, mocked AWS provider: presets, naming, tag and
> prod guards) and pytest (the parker Lambda against moto). It has not been
> applied to a live account from this repository; treat it as a reference you
> read and adapt, not a module to pin blindly.

## Architecture

```mermaid
flowchart LR
  yaml["services.yaml<br/>(one entry per service)"] --> root["root module<br/>yamldecode + for_each"]

  subgraph platform["modules/platform (one per environment)"]
    alb["Shared ALB<br/>HTTPS :443, 404 default<br/>:80 → 443"]
    cluster["ECS cluster<br/>FARGATE + FARGATE_SPOT"]
  end

  subgraph service["modules/service (per entry)"]
    dns["Route 53 alias<br/>name.example.com"]
    rule["Listener rule<br/>host-header"]
    tg["Target group (ip)"]
    svc["ECS service<br/>circuit breaker + rollback"]
    iam["Task role + execution role"]
    logs["Log group<br/>with retention"]
  end

  subgraph parking["modules/parking (non-prod only)"]
    sched["EventBridge Scheduler<br/>stop / start, with time zone"]
    lambda["parker Lambda<br/>desiredCount → 0 and back"]
  end

  root --> platform
  root --> service
  root --> parking
  dns --> alb --> rule --> tg --> svc
  svc --- iam
  svc --- logs
  sched --> lambda -->|UpdateService| svc
```

## What you get per service

| Resource | Details |
|---|---|
| ECS Fargate service | Private subnets, no public IP, deployment circuit breaker with rollback, optional Spot (refused in prod), X86_64 or ARM64 |
| Task definition | Size preset → CPU/memory, `awslogs` driver, plain env vars |
| Target group + listener rule | `host-header = <hostname>.<zone>` on the shared HTTPS listener, optional path patterns |
| Route 53 record | Alias A record to the ALB |
| IAM | Execution role (pull + logs) and a separate, empty task role you attach app permissions to |
| Security group | Ingress only from the ALB on the container port; egress 443 |
| CloudWatch log group | `/ecs/<env>/<name>` with retention (default 30 days) |
| Tags | `owner`, `team`, `env`, `cost_center` on everything, plus `paved-road:*` markers |

## Cost governance

Cost control is built in, not a dashboard you add later.

- **Parking (scale to zero).** Services with `parking.enabled: true` get two
  EventBridge Scheduler schedules (time zone aware). A ~100-line Lambda sets
  `desiredCount` to 0 and later restores the previous value, which it keeps in
  a tag on the service. A service needed 08:00-20:00 on weekdays runs 60 of
  168 hours a week, so roughly 64% of its Fargate compute goes away. Parking is
  refused for `prod` twice: by module validation and in the Lambda. See
  [ADR 0003](docs/decisions/0003-parking-via-desired-count-and-tags.md).
- **Mandatory tags.** `owner`, `team`, `env`, `cost_center` are required by
  variable validation in every module. A service without them fails at `plan`.
  `env` always comes from the stack, never from YAML.
- **AWS Budgets per team.** `budgets = { payments = { limit_usd = 300, notify = [...] } }`
  creates a monthly budget filtered on `team`, alerting at 80% forecast and 100% actual.
- **Size presets.** `small` (0.25 vCPU / 0.5 GB), `medium` (0.5 / 1), `large` (1 / 2).
  Picking from three sizes beats free-form CPU/memory that only ever goes up.
- **Cost report.** `python scripts/cost_report.py` prints monthly spend per
  team from Cost Explorer, with untagged spend shown as its own row.

Tags must be activated as cost allocation tags in Billing before Budgets and
Cost Explorer can use them (`activate_cost_allocation_tags = true` on the
platform module does it from the payer account).

## Quick start

Needs Terraform ≥ 1.6, AWS credentials, a VPC with public and private subnets
(private ones with NAT or VPC endpoints), a public Route 53 zone and an issued
ACM certificate for `*.<zone>`.

```bash
cp services.example.yaml services.yaml && cp terraform.tfvars.example terraform.tfvars
```

```bash
terraform init
```

```bash
AWS_REGION=ap-south-1 terraform apply
```

Then edit `services.yaml` and apply again. The URLs are in `terraform output service_urls`.

## `services.yaml` reference

```yaml
defaults:                 # optional; merged into every service
  size: small
  tags: { cost_center: cc-0000 }
  parking: { enabled: false, timezone: Asia/Kolkata }

services:
  - name: orders-api      # required; 2-24 chars [a-z0-9-]; also the default hostname
    image: public.ecr.aws/nginx/nginx:1.27   # required; tag or digest, never :latest
    tags:                 # required (after merging defaults): owner, team, cost_center
      owner: bob@example.com
      team: payments
```

| Field | Default | Notes |
|---|---|---|
| `name` | required | Unique per environment |
| `image` | required | Must be pinned (`:tag` or `@sha256:`) |
| `port` | `8080` | Container port |
| `size` | `small` | `small` \| `medium` \| `large` |
| `desired_count` | `1` | Applied at creation only (see ADR 0003) |
| `spot` | `false` | `FARGATE_SPOT`; rejected when env is `prod` |
| `cpu_architecture` | `X86_64` | or `ARM64` |
| `hostname` | `name` | Label under `hosted_zone_name` |
| `path_patterns` | `["/*"]` | ALB path patterns on that host |
| `priority` | AWS assigns | Listener rule priority; use your team's band |
| `health_check_path` | `/` | Target group health check |
| `log_retention_days` | `30` | Any value CloudWatch accepts |
| `environment` | `{}` | Plain env vars. No secrets (Secrets Manager support is v0.2) |
| `task_role_policy_arns` | `[]` | Managed policies for the app's own AWS calls |
| `parking.enabled` | `false` | Non-prod only |
| `parking.stop` / `parking.start` | `cron(0 20 ? * MON-FRI *)` / `cron(0 8 ? * MON-FRI *)` | EventBridge Scheduler expressions |
| `parking.timezone` | `UTC` | IANA time zone |
| `tags.owner` / `tags.team` / `tags.cost_center` | required | `env` is added by the stack |

## Layout

```
main.tf, budgets.tf        root: yamldecode + for_each, team budgets
modules/platform/          shared ALB, HTTPS listener, cluster; or look them up (create = false)
modules/service/           everything per service
modules/parking/           schedules + parker Lambda + least-privilege IAM
lambda/parker/             the Lambda and its moto tests
tests/                     terraform test (mocked provider) + Python tests
scripts/cost_report.py     Cost Explorer by tag
examples/single-service/   platform + one service in one state
examples/multi-tenant/     platform state + three team states (payments, search, growth)
docs/decisions/            ADRs
```

## Design decisions

Short ADRs in [`docs/decisions`](docs/decisions):

1. [YAML is the interface for service teams](docs/decisions/0001-yaml-as-the-interface.md)
2. [One shared ALB per environment, host-header routing](docs/decisions/0002-shared-alb-host-routing.md)
3. [Parking sets desiredCount to 0 and keeps state in a tag](docs/decisions/0003-parking-via-desired-count-and-tags.md)
4. [Separate state per team; the platform is found by name](docs/decisions/0004-separate-state-per-team.md)
5. [Cost tags are required, enforced at plan time](docs/decisions/0005-tags-are-required.md)

## How this compares to `terraform-aws-modules/ecs`

[`terraform-aws-modules/ecs`](https://github.com/terraform-aws-modules/terraform-aws-ecs)
is an excellent, general building block: it exposes nearly every ECS option
and makes no decisions about how your organisation should run services. Use it
when you need that flexibility.

This repo sits one layer up. It makes the decisions so service teams do not have to:

| | terraform-aws-modules/ecs | ecs-paved-road |
|---|---|---|
| Scope | Cluster, service, task definition building blocks | Platform layer: ALB routing, DNS, IAM, logs, tags, parking, budgets |
| Interface | Terraform variables (hundreds) | A YAML entry (a dozen fields) |
| Opinions | Few, by design | Many: shared ALB, private tasks, presets, required tags |
| Cost controls | Up to you | Parking, budgets, presets, report |
| Maturity | Widely used, well tested | v0.1, small, read before use |

The two are not exclusive: `modules/service` could be rebuilt on top of the
community modules' service submodule without changing the YAML interface.

## Development

```bash
make check   # fmt/validate (root + examples), tflint, checkov, pytest, terraform test
```

## License

[Apache-2.0](LICENSE)
