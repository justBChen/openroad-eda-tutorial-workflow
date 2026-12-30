# OpenROAD EDA 教程项目交接文档（HANDOFF）

> 本文件面向**脱离当前工作流的外部 AI 或维护者**编写。阅读本文件即可完整理解本教程的创作背景、目标读者、文风红线、源码基线、目录现状以及如何继续修改或排查问题。

## 1. 任务背景与目标

- **任务目标**：深度分析 `The-OpenROAD-Project/OpenROAD`（C++ 核心物理设计引擎）与 `The-OpenROAD-Project/OpenROAD-flow-scripts`（RTL-to-GDSII 自动化流程脚本，下称 ORFS）两个开源仓库，编写一套从零基础到动手开发的简体中文 EDA 软件开发教程。
- **目标读者画像**：具备扎实 C++ 开发经验（数据结构、指针、面向对象、构建系统、图算法、脚本胶水），但**完全没有 IC 设计背景、也没有基础电学和电路知识**的软件程序员。
- **组织形式**：层级目录 + Markdown 文档，按"零基础电学与芯片常识 → 数据格式 → ORFS 跑通全流程 → OpenROAD C++ 架构与 OpenDB → 核心物理设计引擎源码 → 动手开发实战"循序渐进展开，共 8 个大目录、25 篇正文，外加 README 与本文件。
- **生成方式**：由 `/run-tutorial` 自主工作流生成。流程为：防呆盘点 → 派发 repo-reader 子代理核实双仓源码并落盘笔记（`workspace/state/notes/` 共 10 份）→ 按笔记逐章写作（每篇经过 `check_style.py` 自动文风校验钩子）→ 派发 3 个 tutorial-reviewer 分批审校并修复 → 生成本交接文档并锁定元数据。

## 2. 必须死守的写作风格（plain-talk-explainer）

如果你（接手本项目的 AI）需要修改、重写或新增任何章节，**必须严格保持以下风格，绝对不要改成教材腔或考纲体**：

1. **直接切入真实场景**：开篇不背定义，直接把读者放进芯片或代码遇到的具体麻烦里。
2. **顺着因果链一口气讲透**：按"直觉笨办法为什么行不通 → 真正解法怎么绕开死结 → 工程上的核心取舍"自然段落推进。
3. **真实场景优先，克制类比**：尽量留在真实物理和代码语境里讲清楚，不硬套 `快递员`、`餐厅后厨`、`仓库门牌号` 这类出戏比喻；禁用 `好比`、`犹如`、`仿佛`、`宛如`、`打个比方` 这类比喻引导词（自动脚本会拦截；本文件提及禁用词时一律用行内代码形式引用，以通过校验）。
4. **真人口语 + 流畅自然段**：禁用密密麻麻的小标题、`1. 2. 3.` 考纲式编号列表和满屏 `**加粗条目**`（正文加粗每篇不超过 12 处，列表行占比不超过 45%）；禁止 `旨在提供`、`综上所述`、`总而言之`、`核心优势在于`、`值得注意的是`、`不难发现`、`换言之` 等翻译腔套话（自动脚本会拦截）。
5. **先懂再认词**：先把机制讲明白，再在章末"术语与源码对照"小节把英文标准术语（英文原词 + 中文惯称）和 OpenROAD/ORFS 真实源码路径对上号。
6. **严禁编造源码事实**：文中每个文件路径、类名、函数名、Tcl 命令、Makefile 变量、错误码、数字（单元数、行数、默认值）都必须回真实仓库核实；引用配置文件片段必须逐字回读原文，笔记摘要只能当索引不能当引文。

完整的规范原文在主仓 `workflow/STYLE_RULES.md`，自动校验脚本是 `workflow/scripts/check_style.py`（用法：`python3 workflow/scripts/check_style.py --file <路径>` 单文件，不带参数全目录）。修改任何章节后必须重跑并确认 ALL PASSED。

## 3. 分析所基于的源码基线

- **OpenROAD 仓库**：`https://github.com/The-OpenROAD-Project/OpenROAD`
  - 基线分支与提交：`master` / `aa1e171babba08b472ce970494cf2b23c9fb791a`
  - 本地路径：`workspace/repos/OpenROAD`（shallow clone）
  - **重要**：此版本模块全部在顶层 `openroad/` 目录（如 `openroad/gpl`），不是旧版的 `src/`；构建为 Bazel-only（根 CMakeLists.txt 只剩 FATAL_ERROR）。
- **OpenROAD-flow-scripts 仓库**：`https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts`
  - 基线分支与提交：`master` / `e6d1da77a540ea5a06ab35155dd2dccda34c57bf`
  - 本地路径：`workspace/repos/OpenROAD-flow-scripts`（shallow clone），主干在 `flow/`。
- **OpenSTA 子模块**（OpenROAD 的 `openroad/sta`，时序引擎本体）：
  - 提交：`480a5f4e7f0c015f8930bbd5c3d1d7dada48d3ad`
  - 初始 clone 时为空目录，生成教程期间用 `git submodule update --init --depth 1 openroad/sta` 检出。接手后如目录为空需先执行同样命令。
- **教程生成/最近更新时间**：`2026-12-30T17:34:24Z`
- **同步元数据文件**：本目录 `.tutorial-sync-meta.json`（含双仓 sha、子模块 sha、更新时间、章节数）。该文件存在即锁定 `/run-tutorial`，后续更新一律走 `/sync-tutorial`。

## 4. 教程目录与章节清单

```text
workspace/output/openroad-eda-tutorial/
├── README.md                                  # 总入口：基线、阅读路线、体例说明
├── HANDOFF.md                                 # 本文件
├── .tutorial-sync-meta.json                   # 同步元数据（勿手改）
├── 00-导读与全局地图/
│   ├── 01-写给C++程序员的EDA入门指南.md
│   └── 02-OpenROAD与ORFS两个仓库的分工.md
├── 01-零基础电学与芯片常识/
│   ├── 01-芯片里的电到底在干嘛.md
│   ├── 02-晶体管怎么变成0和1的逻辑门.md
│   ├── 03-为什么芯片需要时钟节拍.md
│   └── 04-一块芯片从代码到光刻图纸要走几步.md
├── 02-EDA核心文件格式与数据接口/
│   ├── 01-工艺库与标准单元文件-LEF与Liberty.md
│   ├── 02-网表与约束文件-Verilog与SDC.md
│   └── 03-版图与寄生参数文件-DEF-ODB-SPEF-GDSII.md
├── 03-先跑通全流程-ORFS实战拆解/
│   ├── 01-ORFS目录结构与Makefile调度机制.md
│   ├── 02-六个阶段一步步干了什么.md
│   └── 03-用OpenROAD-GUI看懂芯片版图.md
├── 04-OpenROAD架构与C++工程骨架/
│   ├── 01-OpenROAD源码地图与构建体系.md
│   ├── 02-Tcl命令怎么调到C++函数.md
│   └── 03-核心数据库OpenDB内存模型详解.md
├── 05-物理设计核心引擎源码拆解/
│   ├── 01-布图规划与电源网络-ifp-mpl-pdn-tap.md
│   ├── 02-全局布局与合法化-gpl与dpl.md
│   ├── 03-静态时序分析与时序修复-sta与rsz.md
│   ├── 04-时钟树综合-cts.md
│   ├── 05-全局布线与详细布线-grt-drt-ant.md
│   └── 06-寄生提取与签核收尾-rcx与fin.md
├── 06-从看懂到动手开发EDA/
│   ├── 01-本地调试OpenROAD与阅读单元测试.md
│   ├── 02-基于OpenDB编写自己的分析小工具.md
│   └── 03-排查流程报错的工程套路.md
└── 99-术语与源码速查/
    └── 01-大白话到EDA术语与源码位置对照表.md
```

各章内容一句话见根 README.md 的路线表。99 部分速查表含六张总表：大白话到术语、模块速查、命令归属易错、文件产物、高频错误码、本版本与旧资料差异勘误。

## 5. 关键设计与取舍记录

完整决策日志在主仓 `workspace/state/decisions.md`（13 条），要点摘录：

1. **布局适配**：OpenROAD 新版模块在 `openroad/` 不在 `src/`，全书统一按真实路径写，并在 99 部分勘误表集中澄清。
2. **章节结构**：完整保留工作流蓝图的 8 目录 25 章，未拆合；新版仓库多出的冷门模块（dft、par、psm、upf、syn、pad、wmk 等）不单开章节，在 04/01 模块地图表中一句话带过，保持聚焦 RTL-to-GDSII 主干。
3. **事实来源**：全部技术事实经 10 份 repo-reader 笔记（`workspace/state/notes/`：openroad-core、odb、orfs-flow、floorplan-pdn、placement、timing、cts、routing、extraction-final、gui）核实；笔记是审校与后续 sync 的重要参照，但引用具体片段时仍须回仓库逐字核对（曾发生笔记摘要带省略号导致引文出错一例）。
4. **新版关键事实**（与旧资料差异，写作时已按真实情况处理）：构建 Bazel-only；Tcl 命令改 SWIG %inline 生成；rsz 修复合并为 `repair_timing -setup/-hold`；`estimate_parasitics` 属 est；`pin_access` 属 drt；`repair_antennas` 属 grt；`write_guides` 属 odb；mpl 主命令 `rtl_macro_placer`；dpl 默认协商合法化（无 Abacus）；gpl 线长是 WA 模型；OpenSTA 多工况改 scene + analysis corner；ORFS 阶段编号变化（1_2_yosys.v、3_2_place_iop、5_3_fillcell）；根级 flow/config.mk 不存在。
5. **审校仲裁**：3 个 reviewer 共报 22 条，采纳 20 条、驳回 2 条（sky130hd 主库单元数 428 经两次独立 grep 复核维持；`waXExpMinSumX` 成员经 grep 确认真实存在）。驳回均留有证据记录。

## 6. 已知边界与待复核项

- 双仓均为 shallow clone，git 历史与 blame 不可用；OpenSTA 子模块为浅检出。
- 教程只覆盖 RTL-to-GDSII 主干；3D 流程（flow/scripts/3d.mk）、分布式布线实操、web 查看器细节、syn 模块（ORFS 默认用 Yosys）均只提及未展开。
- 审校中发现的仓库侧疑点（非教程问题，供后续 sync 注意）：sky130hd/config.mk 引用的 `template_pga.cfg` 在该平台目录不存在（nangate45 目录里有）；`flow/scripts/flow.tcl` 单进程入口未见文档引用；gui 的 Qt 最小版本号仓库内无明确写法。
- 数字类事实（单元数 428、模块数 39、Sdc.tcl 五千多行、odb 源文件 370 多个等）以基线提交为准，上游更新后需复核。
- 06/02 的 Python 示例按 `python/openroad/openroad_test.py` 的真实 API 编写，但教程侧未在本地实际执行过（仓库未构建），运行环境以 ORFS setup.sh 装好的为准。
- 主仓 `workspace/output/openroad-eda-tutorial/` 不是独立 git 子仓（config.json 的 tutorial.url 为空），成果由主仓统一跟踪；截至交接时主仓工作区含全部教程文件，未提交。

## 7. 给接手 AI 的修改指南

1. 如果用户指出某章存在电学解释跳步、源码路径过时或文风偏"考纲体"，直接打开对应 Markdown 文件修改即可，无需依赖原工作流脚本；改完必须跑 `python3 workflow/scripts/check_style.py --file <该文件>` 确认通过。
2. 修改涉及 OpenROAD 源码实现细节时，请先核对对应版本的 `openroad/<module>/` 源码（注意：不是旧资料里的 `src/<module>/`）或 ORFS 的 `flow/scripts/*.tcl`，不要凭记忆补充未验证的 API 或参数名；本目录 99 部分的勘误表列出了最常见的旧说法陷阱。
3. 上游更新后的增量修订走 `/sync-tutorial`：它会对比 `.tutorial-sync-meta.json` 里的 sha，只修受影响章节并同步更新本文件；不要重跑 `/run-tutorial`（已被元数据文件锁定）。
4. 需要批量核对事实时，优先读主仓 `workspace/state/notes/` 下的 10 份核实笔记，再抽查仓库原文；笔记中标注"未核实"的条目不可直接当事实引用。
5. 新增章节须沿用现有体例：场景开篇、自然段因果链、章末"术语与源码对照"，文件命名按 `<两位序号>-<中文标题>.md` 并同步更新根 README 的路线表与本文件第 4 节目录树。
