# OpenROAD 与 ORFS 两个仓库的分工

刚接触这套体系的人最容易懵的一件事是：资料里说 OpenROAD 能从 RTL 一路跑到 GDSII，可你 clone 了 OpenROAD 仓库，翻遍了也找不到那条"一键全流程"的 Makefile；而教程演示里敲的 make 命令，路径却在另一个叫 OpenROAD-flow-scripts 的仓库里。到底谁在干活，谁在指挥？这一章把这条线彻底划清。划清之后你有个受益：以后看到任何一条命令、任何一条报错，都能立刻知道该去哪个仓库的哪个目录找答案。

先看引擎仓 OpenROAD。它是一个纯 C++ 大工程，三十九个模块目录全部放在顶层 `openroad/` 下面，编出来是一个 `openroad` 可执行文件。这个文件的本质是一个带设计数据库的交互式 Tcl 解释器：`main()` 解析完命令行参数就把控制权交给 `Tcl_Main`（代码在 `openroad/Main.cc`），启动过程先把各个引擎对象 new 出来挂到单例 `ord::OpenRoad` 上（`openroad/OpenRoad.cc`），数据库指针、时序引擎、布局器、布线器、时钟树综合器都有自己的 getter，然后挨个调用每个模块的 init 函数，把模块的 Tcl 命令注册进解释器。所以你在 openroad 提示符下敲的 `global_placement`，就是 `openroad/gpl` 模块里 C++ 算法的入口；敲 `detailed_placement`，进的就是 `openroad/dpl`。引擎仓只提供能力，不管顺序：它不知道你的设计应该先做什么后做什么，也不管日志存哪、产物叫什么名字。

顺序、路径、产物，全是第二个仓库 OpenROAD-flow-scripts 的事。它的核心是 `flow/Makefile` 加上 `flow/scripts/` 下的一批 Tcl 和 shell 脚本。Makefile 把 RTL-to-GDSII 全流程定义成六个大阶段：synth、floorplan、place、cts、route、finish，直接敲 make 时默认目标 all 会按依赖链把这六个阶段从头跑到底。每个大阶段又拆成带编号的子步骤，比如 place 阶段有 3_1 到 3_5 五步。每个子步骤的执行套路是统一的：Makefile 调 `scripts/flow.sh`，flow.sh 拼装出 `openroad -exit` 加 `scripts/run_step.tcl` 的命令行，而 run_step.tcl 只做一件事，source 环境变量 STEP_TCL 指过来的那个真正的阶段脚本。比如 3_3_place_gp 这一步，source 的就是 `scripts/global_place.tcl`。阶段脚本才是 ORFS 调用 OpenROAD 命令的现场：读入上一阶段的数据库，依次调 `global_placement`、`estimate_parasitics` 这些 Tcl 命令，最后把结果写盘。

两个仓库之间的接力棒是磁盘文件，核心格式是 OpenROAD 自家的二进制数据库 `.odb`，第 02 部分会专门讲它。每个子步骤从 results 目录读上一步的 .odb，在内存里改设计，收尾写出自己的 .odb：`1_synth.odb`、`2_1_floorplan.odb`、`3_5_place_dp.odb`、`4_1_cts.odb`、`5_2_route.odb`，一直到 `6_final.odb`、`6_final.gds`。所有产物按 logs、reports、results、objects 四个目录分类，目录里再按平台名、设计名、variant 名三级分层。这套检查点机制带来一个很实用的性质：任何阶段都能单独重跑，`make gui_route` 能直接把布线结果加载进图形界面看，出了问题就去 logs 里翻对应子步骤的 `.log` 文件。

ORFS 的另一半工作是配置管理。跑一个设计需要知道：RTL 源文件在哪、时序约束文件在哪、用哪个工艺平台、核心利用率给多少。这些全用 make 变量表达，写进 `flow/designs/<平台>/<设计名>/config.mk`。默认设计 gcd 的配置只有十来行：`DESIGN_NAME = gcd`、`PLATFORM = nangate45`、`VERILOG_FILES` 指向 Verilog 源码、`SDC_FILE` 指向约束文件，再加几个密度和利用率参数。工艺平台则由 `flow/platforms/<平台名>/` 提供，里面的 config.mk 指向该平台的 LEF、Liberty、GDS 文件，还配了一批平台级 Tcl 脚本，比如电源网格策略 `pdn.tcl`、轨道生成 `make_tracks.tcl`、RC 模型 `setRC.tcl`。变量传递机制很朴素：make 把它们全部 export 成环境变量，Tcl 脚本里用 `$::env(变量名)` 读。所以你调参数根本不用碰脚本本体，在 config.mk 里覆盖或者命令行传就行，默认值则由 `flow/scripts/variables.yaml` 统一兜底。

还有个小分工要知道：把 RTL 翻译成门级网表的逻辑综合，默认不是 OpenROAD 干的，ORFS 调的是另一个开源工具 Yosys（子步骤 1_1 和 1_2），产物网表 `1_2_yosys.v` 再交给 OpenROAD 转成 `1_synth.odb`。OpenROAD 仓库里也有一个能做综合的 syn 模块，ORFS 里还留着对应的开关脚本 `synth_syn.tcl`，但默认路径就是 Yosys。引擎装在哪也有讲究：`flow/scripts/variables.mk` 里 `OPENROAD_EXE` 的默认值指向 ORFS 仓库根的 `tools/install/OpenROAD/bin/openroad`，也就是先编译安装、再从固定位置取用，环境变量可以随时覆盖成你自己编的版本。ORFS 根目录的 setup.sh、build_openroad.sh、env.sh 这批脚本就是干装依赖、编引擎、配 PATH 这些活的。

分工一句话：OpenROAD 提供一组 Tcl 命令和命令背后的 C++ 算法，ORFS 决定什么时候调哪条命令、读哪个文件、写到哪去。对读源码的人来说，这条线就是查问题的路线图：流程顺序不对、变量没生效、日志找不到，去 ORFS 的 `flow/Makefile` 和 `flow/scripts/`；算法行为奇怪、命令参数不懂、程序崩溃，去 OpenROAD 的 `openroad/` 下对应模块。本书剩下的部分就按这条线组织，第 03 部分把 ORFS 流水线逐阶段拆开，第 04 部分拆 OpenROAD 的工程骨架，第 05 部分逐个进引擎。

## 术语与源码对照

这一章出场的词：**引擎仓**指 OpenROAD，产出 `openroad` 可执行文件；**流程仓**指 ORFS，产出 Makefile 流水线；**Tcl shell** 是 openroad 可执行文件的运行形态；**阶段**（stage）与**子步骤**（step）是 ORFS 的两级调度单位；**检查点**指各子步骤写出的 `.odb` 文件；**平台**（platform）是一套工艺文件的集合；**variant** 是同一设计不同参数组合的产物隔离目录。源码位置：引擎入口在 `workspace/repos/OpenROAD/openroad/Main.cc`，全局单例在 `openroad/OpenRoad.cc` 与 `include/ord/OpenRoad.hh`；流程调度在 `workspace/repos/OpenROAD-flow-scripts/flow/Makefile`，步骤封装在 `flow/scripts/flow.sh` 和 `flow/scripts/run_step.tcl`，变量体系在 `flow/scripts/variables.mk` 和 `flow/scripts/variables.yaml`，设计配置示例在 `flow/designs/nangate45/gcd/config.mk`，平台示例在 `flow/platforms/sky130hd/`。
