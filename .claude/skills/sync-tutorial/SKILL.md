---
name: sync-tutorial
description: 增量拉取 OpenROAD 与 OpenROAD-flow-scripts 的上游更新，仅修订受影响的教程章节并同步更新 HANDOFF.md。
---

# 增量更新 OpenROAD EDA 教程

## Phase 1: `prep`（防呆与双仓 Diff 检测）
1. 运行 `bash workflow/scripts/prep_tutorial_sync.sh`。
2. 若输出 `UP_TO_DATE`，直接向用户汇报双仓无新提交并结束。
3. 若输出 `CHANGES_DETECTED`，读取 `workspace/state/sync_diff_report.json`。

## Phase 2: `analyze_diff`（定位受影响章节）
1. 派发 `repo-reader` 分析变更文件（如 `src/gpl/`、`src/odb/`、`flow/scripts/` 等），判断是否影响已有教程中的架构说明、命令、路径或算法描述。
2. 将受影响章节写入 `workspace/state/tutorial_sync_progress.json` 的 `impacted_chapters`，并把变更判断写入 `workspace/state/decisions.md`。
3. 将 `phase` 更新为 `update_chapters`。

## Phase 3: `update_chapters`（按 plain-talk-explainer 风格局部更新）
1. 逐章修订 `impacted_chapters`，**保持与既有教程完全一致的 `plain-talk-explainer` 口语自然段风格**，不引入考纲体和翻译腔。
2. 每次写入后确保 `check_style.py` 通过，并更新进度 JSON 的 `updated_chapters`。
3. 派发 `tutorial-reviewer` 复核本次改动过的章节。

## Phase 4: `handoff`（刷新元数据与交接文档）
1. 更新 `workspace/output/openroad-eda-tutorial/HANDOFF.md` 中的双仓基线提交号、更新时间和变更说明。
2. 更新 `workspace/output/openroad-eda-tutorial/.tutorial-sync-meta.json` 中的 `openroad_sha`、`orfs_sha` 与 `updated_at`。
3. 将 `workspace/state/tutorial_sync_progress.json` 标记为 `completed`，若教程目录为独立 Git 子仓则提交更新，并向用户汇报本次增量更新摘要。
