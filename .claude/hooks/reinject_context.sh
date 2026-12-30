#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
python3 - "$ROOT_DIR" << 'PYEOF'
from __future__ import annotations

import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
state_dir = root / "workspace/state"

parts = [
    "【永久工作流与文风恢复提示（/clear 或 /compact 后自动生效）】",
    "1. 当前项目：联合分析 workspace/repos/OpenROAD 与 workspace/repos/OpenROAD-flow-scripts，输出面向“有 C++ 经验、零电学与 IC 基础”程序员的循序渐进教程至 workspace/output/openroad-eda-tutorial/。",
    "2. 最高优先级文风约束（plain-talk-explainer，绝不可因压缩而退回教材腔）：",
    "   - 开篇直接切入真实场景和麻烦，不背官方定义；",
    "   - 按“直觉笨办法为什么行不通 -> 真正解法怎么绕开死结 -> 落地关键取舍”用流畅自然段落一口气讲透；",
    "   - 真实场景优先，克制类比，禁用“快递员/餐厅后厨/仓库门牌号”类出戏比喻；",
    "   - 真人口语自然段，禁用考纲体密集列表和满屏加粗条目，禁用“旨在提供/综上所述/总而言之/核心优势在于”等翻译腔套话；",
    "   - 先懂再认词，在段落或章节末尾把行业术语和 OpenROAD/ORFS 真实源码路径对上号。",
    "3. 自主推进与断点续作：优先读取 workspace/state/ 下进度 JSON 从当前未完成章节继续，非致命决策自主拍板并记录到 workspace/state/decisions.md，收尾必须生成独立 HANDOFF.md。",
]

for fn in ("tutorial_init_progress.json", "tutorial_sync_progress.json"):
    p = state_dir / fn
    if p.exists():
        data = json.loads(p.read_text(encoding="utf-8"))
        if data.get("status") == "in_progress":
            parts.append(f"4. 检测到进行中任务 ({fn}) -> phase={data.get('phase')}，请直接续作未完成项。")

snap = state_dir / "last_snapshot.md"
if snap.exists():
    parts.append("5. 最近压缩快照位于 workspace/state/last_snapshot.md，可按需读取。")

payload = {
    "hookSpecificOutput": {
        "hookEventName": "SessionStart",
        "additionalContext": "\n".join(parts),
    }
}
print(json.dumps(payload, ensure_ascii=False))
PYEOF
