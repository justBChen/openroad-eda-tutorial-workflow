#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_FILE="$ROOT_DIR/workflow/config.json"

cd "$ROOT_DIR"
python3 "$ROOT_DIR/workflow/scripts/guard.py" sync-tutorial --config "$CONFIG_FILE"

python3 - "$ROOT_DIR" "$CONFIG_FILE" << 'PYEOF'
from __future__ import annotations

import json
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

root = Path(sys.argv[1])
cfg = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
tut_dir = root / cfg["tutorial"]["path"]
meta = json.loads((tut_dir / cfg["meta_file"]).read_text(encoding="utf-8"))

changes = {}
any_change = False

for key, meta_key in (("openroad", "openroad_sha"), ("orfs", "orfs_sha")):
    r = cfg["repos"][key]
    repo_dir = root / r["path"]
    branch = r["branch"]
    old_sha = meta[meta_key]
    subprocess.run(["git", "-C", str(repo_dir), "fetch", "origin", branch], check=True)
    subprocess.run(["git", "-C", str(repo_dir), "checkout", branch], capture_output=True)
    subprocess.run(["git", "-C", str(repo_dir), "merge", "--ff-only", f"origin/{branch}"], check=True)
    new_sha = subprocess.check_output(["git", "-C", str(repo_dir), "rev-parse", "HEAD"], text=True).strip()
    changed_files = []
    if old_sha != new_sha:
        any_change = True
        diff_res = subprocess.run(
            ["git", "-C", str(repo_dir), "diff", "--name-status", f"{old_sha}..{new_sha}"],
            capture_output=True,
            text=True,
        )
        if diff_res.returncode == 0:
            changed_files = [line for line in diff_res.stdout.splitlines() if line.strip()]
        else:
            changed_files = ["SHALLOW_HISTORY_DIFF_UNAVAILABLE: 请按目录重新比对受影响模块"]
    changes[key] = {
        "old_sha": old_sha,
        "new_sha": new_sha,
        "changed": old_sha != new_sha,
        "changed_files": changed_files[:300],
        "total_changed_files": len(changed_files),
    }

state_dir = root / cfg["state_dir"]
report = {
    "checked_at": datetime.now(timezone.utc).isoformat(),
    "any_change": any_change,
    "repos": changes,
}
(state_dir / "sync_diff_report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

if not any_change:
    print("UP_TO_DATE: OpenROAD 与 OpenROAD-flow-scripts 均无新提交，无需更新教程。")
    sys.exit(0)

sync_prog = {
    "workflow": "sync-tutorial",
    "status": "in_progress",
    "phase": "analyze_diff",
    "openroad_sha": changes["openroad"]["new_sha"],
    "orfs_sha": changes["orfs"]["new_sha"],
    "impacted_chapters": [],
    "updated_chapters": [],
    "updated_at": report["checked_at"],
}
(state_dir / "tutorial_sync_progress.json").write_text(json.dumps(sync_prog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(
    f"CHANGES_DETECTED: OpenROAD 变更 {changes['openroad']['total_changed_files']} 项，"
    f"ORFS 变更 {changes['orfs']['total_changed_files']} 项。详情已写入 workspace/state/sync_diff_report.json。"
)
PYEOF
