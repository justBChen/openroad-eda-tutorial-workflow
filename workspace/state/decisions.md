# 工作流自主决策日志

本文件由工作流在执行过程中自动追加，用于记录目录微调、章节拆合、示例选取与上游变更取舍，减少对用户的打扰，并供最终 `HANDOFF.md` 汇总。

## 2026-12-30 Phase 2 (plan) 目录定稿决策

1. **上游布局变更**：OpenROAD @ aa1e171b 已把所有模块从旧的 `src/` 顶层目录迁移到 `openroad/` 目录（如 `openroad/odb`、`openroad/gpl`、`openroad/drt`）。蓝图里写的 `src/` 路径全部按真实布局改为 `openroad/<module>/`，教程中一律使用真实路径。
2. **章节结构**：完整保留蓝图推荐的 8 个大目录、25 篇章节 + 根 README，未做拆合。理由：蓝图节奏（电学常识 -> 文件格式 -> ORFS 实战 -> 架构 -> 引擎拆解 -> 动手开发）对零基础 C++ 读者已是最平滑路径，且与真实仓库盘点结果不冲突。
3. **冷门模块取舍**：新版仓库出现大量蓝图未覆盖的模块（dft、par、psm、upf、syn、pad、wmk、cgt、est、exa、fsv、ram、cut、dst、rmp、pex、web 等）。决定不为它们单开章节，只在 `04/01 源码地图` 一章里用一句话职责清单带过，保持教程聚焦 RTL-to-GDSII 主干流程，避免零基础读者被支线淹没。
4. **写作与盘点并行**：repo-reader 分 3 批派发（core/odb/orfs-flow 先行）。等待笔记期间先写不依赖引擎细节的 `00/01` 章，缩短总工期；依赖笔记的章节严格等对应 notes 落盘后再写。

## 2026-12-30 Phase 2/3 补充决策（第一批笔记落盘后）

5. **OpenSTA 子模块检出**：OpenROAD @ aa1e171b 的 openroad/sta 是指向 The-OpenROAD-Project/OpenSTA 的子模块，初始 checkout 为空。已执行 `git submodule update --init --depth 1 openroad/sta`，检出到 480a5f4e7f0c015f8930bbd5c3d1d7dada48d3ad。时序章节（05/03）基于真实 OpenSTA 源码写作；HANDOFF.md 需记录此子模块提交号。
6. **构建体系按 Bazel 写**：core 笔记核实根 CMakeLists.txt 已变为纯 FATAL_ERROR，2026-11 起仓库为 Bazel-only（bazelisk build //:openroad）。蓝图里“CMake 构建”的表述过时，04/01 与 06/01 按 Bazel 真实情况写，并向读者说明旧资料里的 CMake 说法已失效。
7. **Tcl 胶水机制按新版写**：旧 makeCmd/defineCmd 宏模式已消失，Tcl 命令改由 SWIG %inline 生成 <Module>_Init 加模块 .tcl 包装。04/02 按此真实机制写。

## 2026-12-30 Phase 3 写作中的事实修正决策

8. **ORFS 配置体系按新版写**：笔记核实根级 flow/config.mk 已不存在，配置拆为 flow/Makefile + flow/scripts/variables.mk + variables.yaml(defaults.py 生成 ?= 默认值) + 平台/设计两级 config.mk。蓝图章节标题里的“config.mk 与变量覆盖规则”按此真实体系写（03/01）。
9. **命令归属按真实 grep 结果写**：pin_access 归 drt、repair_antennas 归 grt、write_guides 归 odb、estimate_parasitics 归 est、repair_clock_inverters 归 rsz、rsz 修复命令已合并为 repair_timing -setup/-hold、mpl 主命令是 rtl_macro_placer。教程一律按这些真实归属写，并在 99 速查表中集中澄清旧资料的常见错误说法。
10. **ideal 转 propagated 时钟**：真实切换点在 clock_tree_synthesis 内部（TritonCTS::setAllClocksPropagated），ORFS final_connect.tcl 的 set_propagated_clock 是重申。01/03 已按此修正。

## 2026-12-31 写作纪律自查记录

11. **配置文件引用必须逐字回读原文**：写 05/01 时引用 sky130hd/pdn.tcl，笔记里该段是带省略号的摘要，直接照写导致 met5 行缺失、命令名笔误（add_pdn_strape）。已回读真实文件全文修正。后续章节凡引用配置/脚本片段，一律先 cat/Read 原文再落笔，笔记摘要只能当索引不能当引文。

## 2026-12-30 Phase 4 (review) 审校结论与仲裁记录

12. **三批 tutorial-reviewer 审校完成**：00-02 部分报 8 条（采纳 7：Verilog 样例补 output_flop2、Sdc.tcl 行数改五千多、LEF 片段补 FOREIGN 与省略标注、OBS 与 ABUTMENT 电源轨概念纠偏、fanout/site 首现补释义；驳回 1：sky130hd 主库单元数经两次独立 grep 均为 428，审校方 452 无法复现，教程措辞收窄为"主力 Liberty 库"消歧）。03-04 部分报 9 条全部采纳（nangate45 实有 tapcell.tcl、gcd config.mk 引文补全 PDN_TCL 等尾部行、odb 源文件数 700 改 370 多、gcd 规模"8000 多个单元"删除、OPENROAD_CMD 补 OR_ARGS、TestLogger 改真实存在的 TestMetrics.cpp、MakeOpendp.cpp"全文"改"核心段"、save_images.tcl 改 save_image 存 .webp、TIEHI/TIELO 改真实变量名 TIEHI_CELL_AND_PORT/TIELO_CELL_AND_PORT）。05-06-99 部分报 5 条（采纳 4：RCX-0514 不存在删除并换真实的 RCX-0520、parseRules 位置改 netRC.cpp、analyze_power_grid 门控并入 final_extracts_parasitics 分支、README 模块数 41 改 39；驳回 1：waXExpMinSumX 经 grep 确认真实存在于 nesterovBase.h:298/310）。
13. **审校后全量复验**：check_style.py 26 文件 ALL PASSED。
