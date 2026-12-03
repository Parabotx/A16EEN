#!/usr/bin/env python3
"""Regression tests for the local A16EEN Reflection journal and startup scheduler."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "a16een-quick-tools"


def run(env, *args):
    result = subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        env=env,
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    try:
        payload = json.loads(result.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        raise AssertionError(
            f"Expected JSON output for {args!r}: {result.stdout!r} {result.stderr!r}"
        )
    return result, payload


with tempfile.TemporaryDirectory() as temporary:
    root = Path(temporary)
    home = root / "home"
    state_home = root / "state"
    home.mkdir()
    env = os.environ.copy()
    env.update({"HOME": str(home), "XDG_STATE_HOME": str(state_home)})

    # Reflection is opt-in and all data is stored in the user's private state directory.
    _, initial = run(env, "reflection", "list")
    assert initial["settings"]["enabled"] is False
    assert initial["entries"] == []

    settings = {
        "enabled": True,
        "daily": True,
        "weekly": True,
        "weekly_day": 6,
        "monthly": True,
        "monthly_day": "last",
    }
    # Use a fixed local date so opt-in and reminder boundaries are deterministic.
    env["A16EEN_REFLECTION_TODAY"] = "2026-12-02"
    result, configured = run(env, "reflection", "settings", json.dumps(settings))
    assert result.returncode == 0
    assert configured["settings"] == settings

    # First activation establishes a baseline; it must not ask for earlier days.
    _, first_start = run(env, "reflection", "startup")
    assert first_start["pending"] == []

    # A daily reminder is created only when the previous session was yesterday.
    env["A16EEN_REFLECTION_TODAY"] = "2026-12-03"
    _, daily_start = run(env, "reflection", "startup")
    assert len(daily_start["pending"]) == 1
    daily = daily_start["pending"][0]
    assert daily["kind"] == "daily"
    assert daily["period_start"] == "2026-12-02"
    assert daily["period_end"] == "2026-12-02"

    # Saving a prompted entry removes it from the pending queue and stores categories.
    payload = {
        "id": daily["id"],
        "kind": "daily",
        "period_start": daily["period_start"],
        "period_end": daily["period_end"],
        "good": "Finished a difficult task",
        "bad": "Stayed up too late",
        "lessons": "Plan the evening earlier",
        "next": "Start work before checking messages",
        "notes": "A useful day overall",
    }
    result, saved = run(env, "reflection", "save", json.dumps(payload))
    assert result.returncode == 0
    assert saved["entry"]["good"] == payload["good"]
    _, current = run(env, "reflection", "list")
    assert len(current["entries"]) == 1
    assert current["pending"] == []

    # A full calendar day without a desktop session is skipped, not replayed as backlog.
    env["A16EEN_REFLECTION_TODAY"] = "2026-12-05"
    _, after_gap = run(env, "reflection", "startup")
    assert all(item["kind"] != "daily" for item in after_gap["pending"])

    # Weekly prompts occur only on the configured weekday (Sunday = 6).
    env["A16EEN_REFLECTION_TODAY"] = "2026-12-06"
    _, weekly_start = run(env, "reflection", "startup")
    weekly = next(item for item in weekly_start["pending"] if item["kind"] == "weekly")
    assert weekly["period_start"] == "2026-11-30"
    assert weekly["period_end"] == "2026-12-06"

    # Re-running the startup check on the same day does not duplicate prompts.
    _, duplicate_check = run(env, "reflection", "startup")
    assert sum(item["id"] == weekly["id"] for item in duplicate_check["pending"]) == 1

    # A monthly prompt is offered only on the selected final day of the month.
    env["A16EEN_REFLECTION_TODAY"] = "2026-12-31"
    _, monthly_start = run(env, "reflection", "startup")
    monthly = next(item for item in monthly_start["pending"] if item["kind"] == "monthly")
    assert monthly["period_start"] == "2026-12-01"
    assert monthly["period_end"] == "2026-12-31"

    result, skipped = run(env, "reflection", "skip", monthly["id"])
    assert result.returncode == 0 and skipped["ok"] is True
    _, after_skip = run(env, "reflection", "list")
    assert all(item["id"] != monthly["id"] for item in after_skip["pending"])

    # Manual entries can fill a missed day without changing the automatic schedule.
    manual = {
        "kind": "daily",
        "date": "2026-12-04",
        "good": "Helped a friend",
        "bad": "",
        "lessons": "",
        "next": "",
        "notes": "",
    }
    result, manual_saved = run(env, "reflection", "save", json.dumps(manual))
    assert result.returncode == 0
    assert manual_saved["entry"]["period_start"] == "2026-12-04"

    # Data is protected with user-only file permissions.
    state_file = state_home / "a16een" / "reflections.json"
    assert state_file.is_file()
    assert (state_file.stat().st_mode & 0o777) == 0o600

    # Turning the feature off clears outstanding reminders and keeps the journal.
    settings["enabled"] = False
    _, disabled = run(env, "reflection", "settings", json.dumps(settings))
    assert disabled["settings"]["enabled"] is False
    _, final_state = run(env, "reflection", "list")
    assert final_state["pending"] == []
    assert len(final_state["entries"]) == 2

print("A16EEN Reflection tests passed.")
