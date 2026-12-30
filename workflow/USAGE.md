# 使用手册

这套工作流用来驱动 Claude Code 自主分析 `OpenROAD` 与 `OpenROAD-flow-scripts` 两个开源仓库，并输出面向 C++ 程序员（零电学/零 IC 基础）的循序渐进 EDA 开发教程。整套流程内置了 `plain-talk-explainer` 文风硬拦截与上下文压缩恢复机制。

## 首次启动步骤

1. 在本地新建或进入你的工作流仓库目录，把本压缩包内容完整解压进去（注意用 `cp -a` 保留 `.claude/` 和 `.gitignore` 等隐藏文件）。
2. 如果你希望教程输出直接同步到自己的 GitHub 仓库，先编辑 `workflow/config.json`，把 `tutorial.url` 填上你的仓库地址；如果暂时只想输出到本地目录 `workspace/output/openroad-eda-tutorial`，留空即可。
3. 运行初始化脚本拉取两个上游仓库并检查环境：

```bash
bash workflow/scripts/bootstrap.sh
```

4. 在仓库根目录启动 Claude Code，执行首次全量生成命令：

```text
/run-tutorial
```

## 断点续作与上下文压缩

OpenROAD 源码体量较大，生成完整教程过程中随时可以主动执行 `/compact` 或 `/clear` 释放上下文，或关闭终端改天再继续：
- 进度、已盘点仓库结构和决策记录全部落盘在 `workspace/state/` 目录。
- `PreCompact` 钩子会在压缩前自动写入快照；`SessionStart` 钩子会在 `/clear`、`/compact` 或重启会话后自动重新注入当前阶段与 `plain-talk-explainer` 写作硬规范，不会丢掉文风要求。
- 压缩或重启后，直接对 Claude 说一句“继续当前教程工作流”即可从断点续跑。

## 后续增量更新

首次全量教程生成完成后，`/run-tutorial` 会被 `guard.py` 自动锁定，防止误触发全量重写。之后当 `OpenROAD` 或 `OpenROAD-flow-scripts` 有新提交时，只需执行：

```text
/sync-tutorial
```

工作流会自动拉取两个上游仓的新提交，分析 `git diff` 影响范围，仅更新受影响的教程章节并刷新 `HANDOFF.md`。
