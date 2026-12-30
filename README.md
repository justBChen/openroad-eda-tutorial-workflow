# OpenROAD EDA 教程自动化工作流

基于 Claude Code CLI 的自主文档生成工作流：联合分析 [OpenROAD](https://github.com/The-OpenROAD-Project/OpenROAD) 与 [OpenROAD-flow-scripts](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts)，面向**有 C++ 经验但零电学、零 IC 基础**的程序员，编写循序渐进的 EDA 软件开发教程。

## 核心特性

- **双仓联合分析**：同时跟踪 `OpenROAD`（C++ 物理设计引擎）与 `OpenROAD-flow-scripts`（RTL-to-GDSII 流程脚本），打通从流程脚本到 C++ 源码的完整链路。
- **`plain-talk-explainer` 文风防漂移**：把“真实场景切入、因果链一口气讲透、克制类比、真人口语自然段、先懂再认词、禁用考纲体与翻译腔”写入 `CLAUDE.md`、`STYLE_RULES.md`、`SessionStart` 钩子与 `PostToolUse` 写后硬拦截脚本，即使反复 `/compact` 或 `/clear` 也不会丢掉文风。
- **断点续作与防呆护栏**：全状态落盘在 `workspace/state/`；首次全量生成使用 `/run-tutorial`，完成后自动锁定，后续更新统一走 `/sync-tutorial` 增量同步。
- **独立交接文档**：流程收尾自动输出 `HANDOFF.md`，方便后续脱离本工作流交给其他 AI 继续打磨或排错。

## 快速开始

```bash
bash workflow/scripts/bootstrap.sh
claude
# 在 Claude Code 中首次生成：
/run-tutorial
# 后续上游更新时增量同步：
/sync-tutorial
```

详细操作说明见 [workflow/USAGE.md](workflow/USAGE.md)。
