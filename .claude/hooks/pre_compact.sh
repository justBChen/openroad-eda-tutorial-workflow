#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
python3 - "$ROOT_DIR" << 'PYEOF'
from __future__ import annotations

import json
from datetime import datetime, timezone
from pathlib import Path
import sys

root = Path(sys.argv[1])
state_dir = root / "workspace/state"
state_dir.mkdir(parents=True, exist_ok=True)

lines = [
    f"# 上下文压缩前自动快照 ({datetime.now(timezone.utc).isoformat()})",
    "",
    "## 不可丢失的最高约束（plain-talk-explainer）",
    "- 目标读者：有 C++ 经验但零电学、零 IC 基础的小白，必须循序渐进。",
    "- 写作方式：直接切入真实麻烦 -> 因果链自然段一口气讲透 -> 真实场景优先克制类比 -> 真人口语自然段 -> 末尾再做术语与源码映射。",
    "- 严格禁用：考纲体密集列表/满屏加粗条目、翻译腔书面套话（旨在提供/综上所述/总而言之/核心优势在于）、生硬出戏类比（快递员/餐厅后厨/仓库门牌号）。",
    "- 全流程尽量自主完成不反复打扰用户，收尾必须输出完整 `HANDOFF.md`。",
    "",
    "## 当前磁盘进度状态",
]

for fn in ("tutorial_init_progress.json", "tutorial_sync_progress.json"):
    p = state_dir / fn
    if p.exists():
        lines.append(f"### {fn}")
        lines.append("```json")
        lines.append(p.read_text(encoding="utf-8").strip())
        lines.append("```")

(state_dir / "last_snapshot.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
PYEOF
