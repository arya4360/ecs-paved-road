import sys
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))

import cost_report  # noqa: E402

RESULTS = [
    {
        "TimePeriod": {"Start": "2026-10-01", "End": "2026-11-01"},
        "Groups": [
            {"Keys": ["team$payments"], "Metrics": {"UnblendedCost": {"Amount": "120.50", "Unit": "USD"}}},
            {"Keys": ["team$"], "Metrics": {"UnblendedCost": {"Amount": "9.50", "Unit": "USD"}}},
        ],
    },
    {
        "TimePeriod": {"Start": "2026-11-01", "End": "2026-12-01"},
        "Groups": [
            {"Keys": ["team$payments"], "Metrics": {"UnblendedCost": {"Amount": "80", "Unit": "USD"}}},
            {"Keys": ["team$search"], "Metrics": {"UnblendedCost": {"Amount": "40", "Unit": "USD"}}},
        ],
    },
]


class FakeCE:
    def __init__(self, pages):
        self.pages = pages
        self.calls = []

    def get_cost_and_usage(self, **kwargs):
        self.calls.append(kwargs)
        return self.pages[len(self.calls) - 1]


def test_parse_groups_by_tag_and_names_untagged():
    table = cost_report.parse(RESULTS, "team")
    assert table == {
        "payments": {"2026-10": 120.5, "2026-11": 80.0},
        cost_report.UNTAGGED: {"2026-10": 9.5},
        "search": {"2026-11": 40.0},
    }


def test_render_sorts_by_spend_and_totals():
    out = cost_report.render(cost_report.parse(RESULTS, "team"), "team").splitlines()
    assert out[2].startswith("payments")
    assert out[-1].split()[-1] == "250.00"


def test_month_range_crosses_year_boundary():
    assert cost_report.month_range(date(2026, 2, 15), 3) == ("2025-11-01", "2026-02-16")


def test_fetch_follows_pagination():
    ce = FakeCE([
        {"ResultsByTime": RESULTS[:1], "NextPageToken": "t1"},
        {"ResultsByTime": RESULTS[1:]},
    ])
    assert cost_report.fetch("2026-10-01", "2026-12-01", "team", client=ce) == RESULTS
    assert ce.calls[1]["NextPageToken"] == "t1"
    assert ce.calls[0]["GroupBy"] == [{"Type": "TAG", "Key": "team"}]
