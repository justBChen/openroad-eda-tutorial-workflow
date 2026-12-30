---
name: run-tutorial
description: 首次全量分析 OpenROAD 与 OpenROAD-flow-scripts 并生成面向零电学基础 C++ 程序员的循序渐进 EDA 教程（仅首次允许执行，完成后自动锁定）。
---

# 首次全量生成 OpenROAD EDA 教程

严格按以下阶段推进，每完成一步立即写盘更新 `workspace/state/tutorial_init_progress.json`，确保随时 `/clear` 或 `/compact` 都能断点续作：

## Phase 1: `prep`（防呆与双仓盘点）
1. 运行 `bash workflow/scripts/prep_tutorial_init.sh`。如果脚本返回非 0（例如已完成过首次生成），立即停止并如实告知用户应改用 `/sync-tutorial`。
2. 读取 `workflow/STYLE_RULES.md`、`workflow/CURRICULUM_BLUEPRINT.md` 与 `workspace/state/repo_inventory.json`。

## Phase 2: `plan`（双仓核验与大纲定稿）
1. 分批派发 `repo-reader` 子代理，把 `OpenROAD`（核心架构、`odb`、`ifp`/`mpl`/`pdn`/`tap`、`gpl`/`dpl`、`sta`/`rsz`、`cts`、`grt`/`drt`/`ant`、`rcx`/`fin`、`gui`）与 `OpenROAD-flow-scripts`（`flow/Makefile`、`flow/scripts/`、`flow/platforms/`）的真实源码结构整理到 `workspace/state/notes/`。
2. 结合 `workflow/CURRICULUM_BLUEPRINT.md` 和真实盘点结果，自主确定最终章节列表，写入 `workspace/state/tutorial_init_progress.json` 的 `pending_chapters`，并将目录取舍写入 `workspace/state/decisions.md`（不打扰用户）。
3. 将 `phase` 更新为 `write_chapters`。

## Phase 3: `write_chapters`（按顺序逐章写作与落盘）
按 `00 → 01 → 02 → 03 → 04 → 05 → 06 → 99` 的循序渐进顺序，每次专注写完 1 到 2 篇文档：
1. 写之前先读对应 `workspace/state/notes/<topic>.md`（必要时派 `repo-reader` 补充细节）。
2. 严格按 `workflow/STYLE_RULES.md`（`plain-talk-explainer` 五步法）写作：真实现场切入 -> 因果链自然段一口气讲透 -> 克制类比 -> 真人口语自然段 -> 末尾术语与源码映射；禁用考纲体与翻译腔。
3. 写入后会自动触发 `post_write_check.sh` 校验；若被拦截，立即按报错改写直到通过。
4. 每写完 1 篇，立刻把该路径从 `pending_chapters` 移到 `completed_chapters` 并保存进度 JSON。
5. 当 `pending_chapters` 为空时，写好教程根目录 `README.md`，将 `phase` 更新为 `review`。

## Phase 4: `review`（质量审校）
1. 运行 `python3 workflow/scripts/check_style.py` 确认全部章节 `ALL PASSED`。
2. 分批派发 `tutorial-reviewer` 抽查并修复任何“零基础跳步”“文风退化”或“源码路径偏差”。
3. 将 `phase` 更新为 `handoff`。

## Phase 5: `handoff`（元数据锁定、交接文档与提交）
1. 按 `workflow/HANDOFF_TEMPLATE.md` 生成完整的 `workspace/output/openroad-eda-tutorial/HANDOFF.md`，如实填满双仓提交号、章节清单、关键决策记录与已知边界。
2. 写入 `workspace/output/openroad-eda-tutorial/.tutorial-sync-meta.json`（包含 `openroad_sha`、`orfs_sha`、`updated_at`、`chapter_count`），此文件一旦落盘即永久锁定 `/run-tutorial`。
3. 将 `workspace/state/tutorial_init_progress.json` 的 `status` 更新为 `completed`、`phase` 更新为 `done`。
4. 若 `workspace/output/openroad-eda-tutorial` 是独立 Git 子仓，则在子仓内 `git add -A && git commit` 并尝试推送；最后在主仓汇报完成摘要与 `HANDOFF.md` 路径。
