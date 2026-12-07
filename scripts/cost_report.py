#!/usr/bin/env python3
"""Monthly AWS cost per `team` tag, from Cost Explorer.

    python scripts/cost_report.py                 # last 3 full months + month to date
    python scripts/cost_report.py --months 6 --tag cost_center --csv

Needs ce:GetCostAndUsage and the tag activated as a cost allocation tag.
Cost Explorer charges USD 0.01 per API request; one run makes one or two.
Spend with no tag is reported as "(untagged)": that number should trend to zero.
"""

from __future__ import annotations

import argparse
import csv
import sys
from collections import defaultdict
from datetime import date
from typing import Any, Iterable

UNTAGGED = "(untagged)"


def month_range(today: date, months: int) -> tuple[str, str]:
    """Start of the month `months` full months ago, and tomorrow (CE end is exclusive)."""
    y, m = today.year, today.month - months
    while m <= 0:
        m += 12
        y -= 1
    end = date.fromordinal(today.toordinal() + 1)
    return date(y, m, 1).isoformat(), end.isoformat()


def parse(results_by_time: Iterable[dict[str, Any]], tag: str) -> dict[str, dict[str, float]]:
    """Cost Explorer ResultsByTime -> {tag_value: {YYYY-MM: amount}}."""
    table: dict[str, dict[str, float]] = defaultdict(dict)
    prefix = f"{tag}$"
    for period in results_by_time:
        month = period["TimePeriod"]["Start"][:7]
        for group in period.get("Groups", []):
            key = group["Keys"][0]
            value = key[len(prefix):] if key.startswith(prefix) else key
            amount = float(group["Metrics"]["UnblendedCost"]["Amount"])
            name = value or UNTAGGED
            table[name][month] = table[name].get(month, 0.0) + amount
    return dict(table)


def render(table: dict[str, dict[str, float]], tag: str) -> str:
    months = sorted({m for row in table.values() for m in row})
    rows = sorted(table.items(), key=lambda kv: -sum(kv[1].values()))
    width = max([len(tag), len(UNTAGGED)] + [len(k) for k in table])
    header = f"{tag:<{width}}  " + "  ".join(f"{m:>10}" for m in months) + f"  {'total':>10}"
    lines = [header, "-" * len(header)]
    for name, by_month in rows:
        cells = "  ".join(f"{by_month.get(m, 0.0):>10.2f}" for m in months)
        lines.append(f"{name:<{width}}  {cells}  {sum(by_month.values()):>10.2f}")
    totals = "  ".join(f"{sum(r.get(m, 0.0) for r in table.values()):>10.2f}" for m in months)
    grand = sum(sum(r.values()) for r in table.values())
    lines += ["-" * len(header), f"{'total':<{width}}  {totals}  {grand:>10.2f}"]
    return "\n".join(lines)


def fetch(start: str, end: str, tag: str, client: Any = None) -> list[dict[str, Any]]:
    if client is None:
        import boto3

        client = boto3.client("ce", region_name="us-east-1")  # Cost Explorer is global, served from us-east-1
    out: list[dict[str, Any]] = []
    kwargs: dict[str, Any] = {
        "TimePeriod": {"Start": start, "End": end},
        "Granularity": "MONTHLY",
        "Metrics": ["UnblendedCost"],
        "GroupBy": [{"Type": "TAG", "Key": tag}],
    }
    while True:
        resp = client.get_cost_and_usage(**kwargs)
        out.extend(resp["ResultsByTime"])
        token = resp.get("NextPageToken")
        if not token:
            return out
        kwargs["NextPageToken"] = token


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--tag", default="team", help="cost allocation tag to group by (default: team)")
    p.add_argument("--months", type=int, default=3, help="full months before the current one (default: 3)")
    p.add_argument("--csv", action="store_true", help="CSV on stdout instead of a table")
    args = p.parse_args(argv)

    start, end = month_range(date.today(), args.months)
    table = parse(fetch(start, end, args.tag), args.tag)

    if args.csv:
        months = sorted({m for row in table.values() for m in row})
        w = csv.writer(sys.stdout)
        w.writerow([args.tag, *months])
        for name, by_month in sorted(table.items()):
            w.writerow([name, *(f"{by_month.get(m, 0.0):.2f}" for m in months)])
    else:
        print(f"Unblended cost (USD) by tag '{args.tag}', {start} to {end} (exclusive)\n")
        print(render(table, args.tag))
    return 0


if __name__ == "__main__":
    sys.exit(main())
