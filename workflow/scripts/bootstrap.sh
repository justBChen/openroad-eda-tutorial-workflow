#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_FILE="${1:-$ROOT_DIR/workflow/config.json}"

chmod +x "$ROOT_DIR"/workflow/scripts/*.sh "$ROOT_DIR"/workflow/scripts/*.py "$ROOT_DIR"/.claude/hooks/*.sh

if [ ! -d "$ROOT_DIR/.git" ]; then
  git -C "$ROOT_DIR" init -b main
  echo "INFO: 当前目录已初始化为 Git 仓库 (branch: main)。"
fi

python3 - "$ROOT_DIR" "$CONFIG_FILE" << 'PYEOF'
from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

root_dir = Path(sys.argv[1])
cfg = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))


def is_in_git_index(rel_path: str) -> bool:
    res = subprocess.run(
        ["git", "-C", str(root_dir), "ls-files", "--stage", "--", rel_path],
        capture_output=True,
        text=True,
    )
    return res.returncode == 0 and bool(res.stdout.strip())


def ensure_non_empty_remote(url: str, branch: str, title: str) -> None:
    res = subprocess.run(["git", "ls-remote", "--heads", url], capture_output=True, text=True)
    if res.returncode != 0:
        print(f"ERROR: 无法访问远端仓库 {url}，请检查网络或 Git 鉴权：\n{res.stderr}", file=sys.stderr)
        sys.exit(2)
    if res.stdout.strip():
        return
    print(f"INFO: 远端仓库 {url} 当前为空仓库，正在创建初始提交并推送到 {branch} 分支...")
    with tempfile.TemporaryDirectory(prefix="seed_repo_") as tmp:
        seed = Path(tmp) / "repo"
        seed.mkdir()
        subprocess.run(["git", "-C", str(seed), "init", "-b", branch], check=True)
        (seed / "README.md").write_text(f"# {title}\n\n等待工作流首次生成内容。\n", encoding="utf-8")
        subprocess.run(["git", "-C", str(seed), "add", "README.md"], check=True)
        subprocess.run(["git", "-C", str(seed), "commit", "-m", "chore: initial commit"], check=True)
        subprocess.run(["git", "-C", str(seed), "remote", "add", "origin", url], check=True)
        subprocess.run(["git", "-C", str(seed), "push", "-u", "origin", branch], check=True)


def ensure_submodule(url: str, branch: str, rel_path: str, is_output: bool, title: str, shallow: bool = False) -> None:
    target = root_dir / rel_path
    if target.exists() and (target / ".git").exists():
        print(f"OK: 子仓已存在 -> {rel_path}")
        return
    if is_in_git_index(rel_path):
        print(f"INFO: 子仓已在 Git 索引中，正在拉取初始化 -> {rel_path}")
        cmd = ["git", "-C", str(root_dir), "-c", "protocol.file.allow=always", "submodule", "update", "--init"]
        if shallow:
            cmd.extend(["--depth", "1"])
        cmd.extend(["--", rel_path])
        subprocess.run(cmd, check=True)
        print(f"OK: 已初始化既有子仓 -> {rel_path}")
        return
    if is_output:
        ensure_non_empty_remote(url, branch, title)
    target.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["git", "-C", str(root_dir), "-c", "protocol.file.allow=always", "submodule", "add", "-b", branch]
    if shallow:
        cmd.extend(["--depth", "1"])
    cmd.extend([url, rel_path])
    subprocess.run(cmd, check=True)
    print(f"OK: 已挂载子仓 -> {rel_path} ({url})")


for key, title in (("openroad", "OpenROAD"), ("orfs", "OpenROAD-flow-scripts")):
    r = cfg["repos"][key]
    ensure_submodule(r["url"], r["branch"], r["path"], False, title, shallow=bool(r.get("shallow", True)))

tut = cfg["tutorial"]
if tut.get("url"):
    ensure_submodule(tut["url"], tut["branch"], tut["path"], True, "openroad-eda-tutorial", shallow=False)
else:
    tut_dir = root_dir / tut["path"]
    tut_dir.mkdir(parents=True, exist_ok=True)
    print(f"OK: 教程将输出到本地目录 -> {tut['path']}（如需独立远端仓库，可在 workflow/config.json 填写 tutorial.url）")
PYEOF

bash "$ROOT_DIR/.claude/hooks/reinject_context.sh" > /dev/null
echo ""
echo "OpenROAD 与 OpenROAD-flow-scripts 环境准备完成！启动 claude 后执行 /run-tutorial 开始生成教程。"
