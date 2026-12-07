import sys
from pathlib import Path

import boto3
import pytest
from moto import mock_aws

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))

CLUSTER = "paved-dev"
REGION = "ap-south-1"


@pytest.fixture(autouse=True)
def _fake_aws_env(monkeypatch):
    # Never let a test reach a real account.
    for key in ("AWS_PROFILE", "AWS_SESSION_TOKEN"):
        monkeypatch.delenv(key, raising=False)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    monkeypatch.setenv("AWS_DEFAULT_REGION", REGION)


@pytest.fixture
def ecs():
    with mock_aws():
        client = boto3.client("ecs", region_name=REGION)
        # Service tagging needs the long ARN format.
        client.put_account_setting(name="serviceLongArnFormat", value="enabled")
        client.create_cluster(clusterName=CLUSTER)
        client.register_task_definition(
            family="app",
            containerDefinitions=[{"name": "app", "image": "public.ecr.aws/nginx/nginx:1.27", "memory": 512}],
        )
        yield client


@pytest.fixture
def make_service(ecs):
    def _make(name: str, desired: int = 2, env: str = "dev") -> str:
        resp = ecs.create_service(
            cluster=CLUSTER,
            serviceName=name,
            taskDefinition="app",
            desiredCount=desired,
            tags=[{"key": "env", "value": env}],
        )
        return resp["service"]["serviceArn"]

    return _make


def desired_count(ecs, name: str) -> int:
    return ecs.describe_services(cluster=CLUSTER, services=[name])["services"][0]["desiredCount"]


def tags_of(ecs, arn: str) -> dict:
    return {t["key"]: t["value"] for t in ecs.list_tags_for_resource(resourceArn=arn)["tags"]}
