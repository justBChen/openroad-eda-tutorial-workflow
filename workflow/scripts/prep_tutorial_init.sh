#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_FILE="$ROOT_DIR/workflow/config.json"

cd "$ROOT_DIR"
python3 "$ROOT_DIR/workflow/scripts/guard.py" init-tutorial --config "$CONFIG_FILE"

python3 - "$ROOT_DIR" "$CONFIG_FILE" << 'PYEOF'
from __future__ import annotations

import json
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

root = Path(sys.argv[1])
cfg = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))

inventory = {
    "scanned_at": datetime.now(timezone.utc).isoformat(),
    "repos": {},
}

for key in ("openroad", "orfs"):
    repo_dir = root / cfg["repos"][key]["path"]
    sha = subprocess.check_output(["git", "-C", str(repo_dir), "rev-parse", "HEAD"], text=True).strip()
    top_entries = sorted(p.name for p in repo_dir.iterdir() if not p.name.startswith("."))
    src_modules = []
    if (repo_dir / "src").is_dir():
        src_modules = sorted(p.name for p in (repo_dir / "src").iterdir() if p.is_dir())
    flow_scripts = []
    if (repo_dir / "flow/scripts").is_dir():
        flow_scripts = sorted(p.name for p in (repo_dir / "flow/scripts").iterdir() if p.is_file())
    inventory["repos"][key] = {
        "path": cfg["repos"][key]["path"],
        "branch": cfg["repos"][key]["branch"],
        "sha": sha,
        "top_entries": top_entries,
        "src_modules": src_modules,
        "flow_scripts": flow_scripts,
    }

state_dir = root / cfg["state_dir"]
state_dir.mkdir(parents=True, exist_ok=True)
(state_dir / "notes").mkdir(parents=True, exist_ok=True)
(state_dir / "repo_inventory.json").write_text(json.dumps(inventory, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

prog_path = state_dir / "tutorial_init_progress.json"
prog = json.loads(prog_path.read_text(encoding="utf-8")) if prog_path.exists() else {}
if prog.get("status") not in ("in_progress", "completed"):
    prog = {
        "workflow": "run-tutorial",
        "status": "in_progress",
        "phase": "plan",
        "openroad_sha": inventory["repos"]["openroad"]["sha"],
        "orfs_sha": inventory["repos"]["orfs"]["sha"],
        "completed_chapters": [],
        "pending_chapters": [],
        "updated_at": inventory["scanned_at"],
    }
    prog_path.write_text(json.dumps(prog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

print(
    f"READY: 已盘点双仓 -> OpenROAD ({inventory['repos']['openroad']['sha'][:10]}, "
    f"{len(inventory['repos']['openroad']['src_modules'])} 个 src 模块), "
    f"ORFS ({inventory['repos']['orfs']['sha'][:10]}, "
    f"{len(inventory['repos']['orfs']['flow_scripts'])} 个 flow/scripts 文件)。"
)
PYEOF
