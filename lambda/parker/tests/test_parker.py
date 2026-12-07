import pytest

import parker
from conftest import CLUSTER, desired_count, tags_of


def run(ecs, action, *services):
    return parker.handler({"action": action, "cluster": CLUSTER, "services": list(services)}, None, ecs=ecs)


def test_park_scales_to_zero_and_remembers_count(ecs, make_service):
    arn = make_service("api", desired=3)

    out = run(ecs, "park", "api")

    assert out["results"] == [{"service": "api", "status": "parked", "previous_desired_count": 3}]
    assert desired_count(ecs, "api") == 0
    assert tags_of(ecs, arn)[parker.PARKED_TAG] == "3"


def test_unpark_restores_count_and_removes_tag(ecs, make_service):
    arn = make_service("api", desired=3)
    run(ecs, "park", "api")

    out = run(ecs, "unpark", "api")

    assert out["results"][0]["status"] == "unparked"
    assert desired_count(ecs, "api") == 3
    assert parker.PARKED_TAG not in tags_of(ecs, arn)


def test_park_twice_does_not_overwrite_saved_count(ecs, make_service):
    make_service("api", desired=4)
    run(ecs, "park", "api")

    out = run(ecs, "park", "api")

    assert out["results"][0]["status"] == "skipped"
    run(ecs, "unpark", "api")
    assert desired_count(ecs, "api") == 4


def test_unpark_without_park_is_a_noop(ecs, make_service):
    make_service("api", desired=2)

    out = run(ecs, "unpark", "api")

    assert out["results"][0] == {"service": "api", "status": "skipped", "reason": "not parked"}
    assert desired_count(ecs, "api") == 2


def test_service_already_at_zero_is_not_recorded(ecs, make_service):
    arn = make_service("idle", desired=0)

    out = run(ecs, "park", "idle")

    assert out["results"][0]["status"] == "skipped"
    assert parker.PARKED_TAG not in tags_of(ecs, arn)


def test_prod_is_refused_even_if_scheduled(ecs, make_service):
    make_service("billing", desired=2, env="prod")

    out = run(ecs, "park", "billing")

    assert out["results"][0]["status"] == "refused"
    assert desired_count(ecs, "billing") == 2


def test_one_missing_service_does_not_block_the_others(ecs, make_service):
    make_service("api", desired=2)

    with pytest.raises(parker.ParkingError) as err:
        run(ecs, "park", "does-not-exist", "api")

    assert "does-not-exist" in str(err.value)
    assert desired_count(ecs, "api") == 0


def test_corrupt_tag_is_reported_not_guessed(ecs, make_service):
    arn = make_service("api", desired=2)
    ecs.tag_resource(resourceArn=arn, tags=[{"key": parker.PARKED_TAG, "value": "two"}])

    with pytest.raises(parker.ParkingError):
        run(ecs, "unpark", "api")

    assert desired_count(ecs, "api") == 2


@pytest.mark.parametrize(
    "event",
    [
        {"action": "stop", "cluster": CLUSTER, "services": ["api"]},
        {"action": "park", "services": ["api"]},
        {"action": "park", "cluster": CLUSTER, "services": []},
        {"action": "park", "cluster": CLUSTER, "services": "api"},
    ],
)
def test_bad_events_are_rejected(ecs, event):
    with pytest.raises(ValueError):
        parker.handler(event, None, ecs=ecs)
