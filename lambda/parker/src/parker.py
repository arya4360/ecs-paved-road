"""Park (scale to zero) and unpark non-prod ECS services.

Invoked by EventBridge Scheduler with:

    {"action": "park" | "unpark", "cluster": "<name or ARN>", "services": ["<name>", ...]}

park:   remember desiredCount in a tag on the service, then set desiredCount = 0.
unpark: restore desiredCount from that tag, then remove the tag.

Both are idempotent. Services tagged env=prod are always refused, whatever
the schedule says. Errors on one service do not stop the others; the
invocation fails at the end so the failure is visible in Lambda metrics.
"""

from __future__ import annotations

import logging
from typing import Any

import boto3
from botocore.exceptions import ClientError

PARKED_TAG = "paved-road:parked-desired-count"
ENV_TAG = "env"
ACTIONS = ("park", "unpark")

log = logging.getLogger()
log.setLevel(logging.INFO)


class ParkingError(RuntimeError):
    """Raised after processing when at least one service failed."""


def handler(event: dict[str, Any], context: Any = None, ecs: Any = None) -> dict[str, Any]:
    action = event.get("action")
    cluster = event.get("cluster")
    services = event.get("services") or []

    if action not in ACTIONS:
        raise ValueError(f"action must be one of {ACTIONS}, got {action!r}")
    if not cluster or not isinstance(services, list) or not services:
        raise ValueError("event needs 'cluster' and a non-empty 'services' list")

    ecs = ecs or boto3.client("ecs")
    step = park if action == "park" else unpark

    results = []
    for name in services:
        try:
            results.append(step(ecs, cluster, name))
        except (ClientError, LookupError) as exc:
            log.error("%s %s/%s failed: %s", action, cluster, name, exc)
            results.append({"service": name, "status": "error", "reason": str(exc)})

    for r in results:
        log.info("%s %s", action, r)

    summary = {"action": action, "cluster": cluster, "results": results}
    if any(r["status"] == "error" for r in results):
        raise ParkingError(str(summary))
    return summary


def park(ecs: Any, cluster: str, name: str) -> dict[str, Any]:
    svc = _describe(ecs, cluster, name)
    arn = svc["serviceArn"]
    tags = _tags(ecs, arn)

    if tags.get(ENV_TAG) == "prod":
        return {"service": name, "status": "refused", "reason": "env=prod is never parked"}
    if PARKED_TAG in tags:
        return {"service": name, "status": "skipped", "reason": "already parked"}

    desired = svc["desiredCount"]
    if desired == 0:
        # Nothing to save; recording 0 would make unpark a no-op forever.
        return {"service": name, "status": "skipped", "reason": "desiredCount already 0"}

    # Tag first: if update_service fails, unpark restores the same count.
    ecs.tag_resource(resourceArn=arn, tags=[{"key": PARKED_TAG, "value": str(desired)}])
    ecs.update_service(cluster=cluster, service=name, desiredCount=0)
    return {"service": name, "status": "parked", "previous_desired_count": desired}


def unpark(ecs: Any, cluster: str, name: str) -> dict[str, Any]:
    svc = _describe(ecs, cluster, name)
    arn = svc["serviceArn"]
    tags = _tags(ecs, arn)

    if PARKED_TAG not in tags:
        return {"service": name, "status": "skipped", "reason": "not parked"}

    try:
        desired = int(tags[PARKED_TAG])
    except ValueError as exc:
        raise LookupError(f"tag {PARKED_TAG}={tags[PARKED_TAG]!r} is not an integer") from exc

    ecs.update_service(cluster=cluster, service=name, desiredCount=desired)
    ecs.untag_resource(resourceArn=arn, tagKeys=[PARKED_TAG])
    return {"service": name, "status": "unparked", "desired_count": desired}


def _describe(ecs: Any, cluster: str, name: str) -> dict[str, Any]:
    resp = ecs.describe_services(cluster=cluster, services=[name])
    active = [s for s in resp.get("services", []) if s.get("status") == "ACTIVE"]
    if not active:
        raise LookupError(f"service {name!r} not found or not ACTIVE in cluster {cluster!r}")
    return active[0]


def _tags(ecs: Any, arn: str) -> dict[str, str]:
    resp = ecs.list_tags_for_resource(resourceArn=arn)
    return {t["key"]: t["value"] for t in resp.get("tags", [])}
