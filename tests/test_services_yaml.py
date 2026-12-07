"""Checks every services YAML in the repo against the same rules the
Terraform variable validations enforce, so a bad example fails in CI in
seconds instead of at plan time."""

import re
from pathlib import Path

import pytest
import yaml

ROOT = Path(__file__).resolve().parents[1]
FILES = sorted(
    p for p in [ROOT / "services.example.yaml", *ROOT.glob("examples/**/services.yaml")] if p.is_file()
)
REQUIRED_TAGS = {"owner", "team", "cost_center"}  # env is added by the stack
NAME = re.compile(r"^[a-z][a-z0-9-]{0,22}[a-z0-9]$")
TAGGED_IMAGE = re.compile(r":[^/]+$")


def load(path):
    doc = yaml.safe_load(path.read_text())
    defaults = doc.get("defaults") or {}
    for svc in doc.get("services") or []:
        merged = {**defaults, **svc}
        merged["tags"] = {**(defaults.get("tags") or {}), **(svc.get("tags") or {})}
        merged["parking"] = {**(defaults.get("parking") or {}), **(svc.get("parking") or {})}
        yield merged


def test_found_files():
    assert len(FILES) >= 5


@pytest.mark.parametrize("path", FILES, ids=lambda p: str(p.relative_to(ROOT)))
def test_services_file_is_valid(path):
    services = list(load(path))
    assert services, "no services"

    names = [s["name"] for s in services]
    assert len(names) == len(set(names)), "duplicate service names"

    priorities = [s["priority"] for s in services if "priority" in s]
    assert len(priorities) == len(set(priorities)), "duplicate listener priorities"

    for s in services:
        assert NAME.match(s["name"]), f"bad name {s['name']!r}"
        assert s.get("size", "small") in {"small", "medium", "large"}
        image = s["image"]
        assert "@sha256:" in image or (TAGGED_IMAGE.search(image) and not image.endswith(":latest")), image
        missing = {k for k in REQUIRED_TAGS if not str(s["tags"].get(k, "")).strip()}
        assert not missing, f"{s['name']}: missing tags {sorted(missing)}"
        assert "env" not in s["tags"], f"{s['name']}: env comes from the stack, not YAML"
        if s["parking"].get("enabled"):
            for key in ("stop", "start"):
                if key in s["parking"]:
                    assert re.match(r"^(cron|rate|at)\(.+\)$", s["parking"][key])
