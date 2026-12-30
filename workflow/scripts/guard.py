#!/usr/bin/env python3
'''工作流防呆守卫：校验双上游仓状态、防止重复全量生成、校验增量更新前置条件。'''

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


def load_config(config_path: Path) -> dict:
    return json.loads(config_path.read_text(encoding="utf-8"))


def git_head(repo_dir: Path) -> str:
    res = subprocess.run(
        ["git", "-C", str(repo_dir), "rev-parse", "HEAD"],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        return ""
    return res.stdout.strip()


def check_repos_ready(root: Path, cfg: dict) -> list[str]:
    errs: list[str] = []
    for key, label in (("openroad", "OpenROAD 上游仓"), ("orfs", "OpenROAD-flow-scripts 上游仓")):
        d = root / cfg["repos"][key]["path"]
        if not d.exists() or not (d / ".git").exists():
            errs.append(f"BLOCKED: {label}未初始化 ({d.relative_to(root)})，请先运行 bash workflow/scripts/bootstrap.sh。")
    tut_dir = root / cfg["tutorial"]["path"]
    if not tut_dir.exists():
        tut_dir.mkdir(parents=True, exist_ok=True)
    return errs


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["init-tutorial", "sync-tutorial"])
    parser.add_argument("--config", default="workflow/config.json")
    args = parser.parse_args()

    root = Path.cwd()
    cfg = load_config(root / args.config)

    errs = check_repos_ready(root, cfg)
    if errs:
        for e in errs:
            print(e, file=sys.stderr)
        return 2

    tut_dir = root / cfg["tutorial"]["path"]
    meta_path = tut_dir / cfg["meta_file"]

    if args.action == "init-tutorial":
        if meta_path.exists():
            print(
                f"BLOCKED: 首次全量教程已经生成完成（检测到 {meta_path.relative_to(root)}）。\n"
                "为防止覆盖已有成果，/run-tutorial 仅允许首次执行一次；后续请改用 /sync-tutorial 做增量更新。",
                file=sys.stderr,
            )
            return 2
        print("OK: 允许执行首次全量教程生成 (/run-tutorial)。")
        return 0

    if args.action == "sync-tutorial":
        if not meta_path.exists():
            print(
                f"BLOCKED: 尚未检测到首次教程元数据 ({meta_path.relative_to(root)})。\n"
                "请先执行 /run-tutorial 完成首次全量教程生成，之后再使用 /sync-tutorial。",
                file=sys.stderr,
            )
            return 2
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
        if not meta.get("openroad_sha") or not meta.get("orfs_sha"):
            print("BLOCKED: 元数据缺少 openroad_sha 或 orfs_sha，请检查 .tutorial-sync-meta.json。", file=sys.stderr)
            return 2
        print("OK: 允许执行增量教程更新 (/sync-tutorial)。")
        return 0

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
