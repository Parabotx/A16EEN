#!/usr/bin/env python3
"""Regression tests for A16EEN's local developer-agent safety boundary."""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "a16een-dev-agent"


def invoke(env, name, args=None, approved=False, expected=0):
    payload = {"name": name, "args": args or {}, "approved": approved}
    result = subprocess.run(
        [sys.executable, str(SCRIPT), "execute"],
        input=json.dumps(payload) + "\n", text=True, capture_output=True,
        env=env, timeout=30,
    )
    assert result.returncode == expected, (name, result.stdout, result.stderr)
    return json.loads(result.stdout)


with tempfile.TemporaryDirectory() as temporary:
    temp = Path(temporary)
    home = temp / "home"
    source = temp / "source"
    source.mkdir()
    (source / "quickshell" / "a16een" / "ui").mkdir(parents=True)
    (source / "scripts").mkdir()
    (source / "docs").mkdir()
    (source / "quickshell" / "a16een" / "ui" / "Example.qml").write_text('import QtQuick\nItem { width: 10 }\n')
    (source / "scripts" / "a16een-ai").write_text("#!/usr/bin/env python3\n")
    (source / "scripts" / "install.sh").write_text("#!/usr/bin/env bash\n")
    (source / "docs" / "ARCHITECTURE.md").write_text("# A16EEN test fixture\n")
    env = os.environ.copy()
    env["HOME"] = str(home)
    env["XDG_CONFIG_HOME"] = str(temp / "config")
    env["XDG_STATE_HOME"] = str(temp / "state")
    env["XDG_DATA_HOME"] = str(temp / "data")
    env["A16EEN_SOURCE_DIR"] = str(source)

    inspected = invoke(env, "dev_inspect_project")
    assert inspected["ok"] and inspected["result"]["name"] == "A16EEN"
    listed = invoke(env, "dev_list_files", {"directory": "quickshell/a16een/ui", "max_depth": 2})
    assert listed["ok"] and any(path.endswith("Example.qml") for path in listed["result"])
    assert any(path.endswith("Example.qml") for path in inspected["result"]["sample_paths"])

    read = invoke(env, "dev_read_file", {"path": "quickshell/a16een/ui/Example.qml"})
    assert read["ok"] and "width: 10" in read["result"]["content"]
    large_file = source / "quickshell/a16een/ui/LargeComponent.qml"
    large_file.write_text("import QtQuick\nItem { property string payload: \"" + ("x" * 85_000) + "\" }\n")
    large_read = invoke(env, "dev_read_file", {"path": "quickshell/a16een/ui/LargeComponent.qml"})
    assert large_read["ok"] and len(large_read["result"]["content"]) > 80_000

    found = invoke(env, "dev_search_code", {"query": "width: 10"})
    assert found["ok"] and found["result"][0]["path"].endswith("Example.qml")

    runtime_file = Path(env["XDG_CONFIG_HOME"]) / "a16een/quickshell/a16een/ui/Example.qml"
    runtime_file.parent.mkdir(parents=True)
    runtime_file.write_text("import QtQuick\nItem { width: 5 }\n")

    prepared = invoke(env, "dev_prepare_changes", {"changes": [
        {"path": "quickshell/a16een/ui/Example.qml", "operation": "write", "content": "import QtQuick\nItem { width: 20 }\n"},
        {"path": "quickshell/a16een/ui/NewFeature.qml", "operation": "write", "content": "import QtQuick\nItem { objectName: \"NewFeature\" }\n"},
    ]})
    assert prepared["ok"] and prepared["status"] == "prepared"
    task_id = prepared["task_id"]
    source_file = source / "quickshell/a16een/ui/Example.qml"
    assert "width: 10" in source_file.read_text()
    assert invoke(env, "dev_validate_task", {"task_id": task_id})["ok"]

    denied = invoke(env, "dev_apply_task", {"task_id": task_id})
    assert denied["requires_confirmation"] and "width: 10" in source_file.read_text()

    applied = invoke(env, "dev_apply_task", {"task_id": task_id}, approved=True)
    assert applied["ok"] and applied["requires_restart"]
    assert "width: 20" in source_file.read_text()
    assert runtime_file.is_file() and "width: 20" in runtime_file.read_text()
    new_file = source / "quickshell/a16een/ui/NewFeature.qml"
    assert new_file.is_file()

    status = invoke(env, "dev_task_status", {"task_id": task_id})
    assert status["ok"] and status["task"]["status"] == "applied"

    rollback_denied = invoke(env, "dev_rollback_task")
    assert rollback_denied["requires_confirmation"]
    rolled = invoke(env, "dev_rollback_task", approved=True)
    assert rolled["ok"] and rolled["status"] == "rolled_back"
    assert "width: 10" in source_file.read_text()
    assert not new_file.exists()
    assert "width: 5" in runtime_file.read_text()

    # The agent can only open the fixed local installer terminal after approval.
    fake_bin = home / "bin"
    fake_bin.mkdir(parents=True)
    fake_foot = fake_bin / "foot"
    fake_foot.write_text("#!/usr/bin/env bash\nprintf '%s\\n' \"$@\" > \"$A16_TEST_FOOT_ARGS\"\nsleep 1\n")
    fake_foot.chmod(0o755)
    env["PATH"] = str(fake_bin) + os.pathsep + env.get("PATH", "")
    env["A16_TEST_FOOT_ARGS"] = str(temp / "foot-args")
    deploy_denied = invoke(env, "dev_open_local_deploy")
    assert deploy_denied["requires_confirmation"]
    deployed = invoke(env, "dev_open_local_deploy", approved=True)
    assert deployed["ok"] and "terminal" in deployed["result"].lower()
    foot_args = Path(env["A16_TEST_FOOT_ARGS"]).read_text()
    assert "--deploy-only" in foot_args and "install.sh" in foot_args

    traversal = invoke(env, "dev_read_file", {"path": "../outside.txt"}, expected=1)
    assert traversal["ok"] is False
    credential = invoke(env, "dev_read_file", {"path": "scripts/gemini-api-key"}, expected=1)
    assert credential["ok"] is False

    # A symlink inside the source tree must not provide an escape route.
    outside = temp / "outside"
    outside.write_text("private\n")
    (source / "escape.txt").symlink_to(outside)
    symlink = invoke(env, "dev_read_file", {"path": "escape.txt"}, expected=1)
    assert symlink["ok"] is False

    # Detect source drift after staging; don't overwrite intervening user edits.
    second = invoke(env, "dev_prepare_changes", {"changes": [
        {"path": "quickshell/a16een/ui/Example.qml", "operation": "write", "content": "import QtQuick\nItem { width: 30 }\n"}
    ]})
    assert invoke(env, "dev_validate_task", {"task_id": second["task_id"]})["ok"]
    source_file.write_text("Item { width: 99 }\n")
    conflict = invoke(env, "dev_apply_task", {"task_id": second["task_id"]}, approved=True, expected=1)
    assert conflict["ok"] is False
    assert "width: 99" in source_file.read_text()

print("A16EEN developer-agent tests passed.")
