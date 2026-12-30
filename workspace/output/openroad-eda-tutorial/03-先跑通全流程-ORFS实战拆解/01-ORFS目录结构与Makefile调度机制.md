# ORFS 目录结构与 Makefile 调度机制

假设你已经按 ORFS 根目录的 setup.sh 装好依赖、用 build_openroad.sh 把引擎编了出来，敲下 make，屏幕上开始滚动日志。现在你有三个很自然的问题：我想改核心利用率，去哪儿改？跑到一半某步挂了，产物和日志在哪？我只想重跑布线，命令是什么？这三个问题的答案分散在 ORFS 的目录结构、Makefile 调度机制和变量体系里，这一章把三样一次拆完。拆完你会发现 ORFS 虽然文件不少，骨架其实相当规整。

先看目录。仓库根下真正跟跑流程有关的就是 `flow/` 一个目录，其余的是配套：`build_openroad.sh` 和 `setup.sh` 负责把引擎和依赖装好（ORFS 把 OpenROAD 引擎源码作为 git 子模块挂在 `tools/OpenROAD/`，编译安装到 `tools/install/` 下，这解释了上一章说的 `OPENROAD_EXE` 默认路径），`env.sh` 把装好的工具加进 PATH，`docker/` 提供容器化环境。进了 `flow/`，六个子目录各司其职：`Makefile` 是总调度；`scripts/` 放每个阶段真正执行的 Tcl 和 shell 脚本；`platforms/` 放工艺平台，nangate45、sky130hd、asap7 这些每个一个目录；`designs/` 放设计配置，按平台再按设计名组织；`util/` 放 Python 工具脚本，日志封装、GDS 合并、DRC/LVS 驱动都在这；`test/` 是流程自身的测试。

Makefile 的调度分三层。最上面是六个大阶段目标加一个总目标，真实的定义就一行：

```makefile
.PHONY: all
all: check-yosys check-openroad synth floorplan place cts route finish
```

直接敲 make 等于 make all，先检查 Yosys 和 OpenROAD 两个可执行文件在不在，然后按序跑六个阶段。第二层是每个大阶段指向一个"阶段检查点"文件，比如 `floorplan: $(RESULTS_DIR)/2_floorplan.odb`。第三层是阶段内部带编号的子步骤，每个子步骤也是一条文件规则。这一层全靠一个叫 do-step 的宏批量生成，看 floorplan 阶段的真实调用：

```makefile
$(eval $(call do-step,2_1_floorplan,$(INPUT_RESULTS_DIR)/1_synth.odb $(TECH_LEF) ...,floorplan))
$(eval $(call do-step,2_2_floorplan_macro,$(RESULTS_DIR)/2_1_floorplan.odb ...,macro_place))
$(eval $(call do-step,2_3_floorplan_tapcell,$(RESULTS_DIR)/2_2_floorplan_macro.odb $(TAPCELL_TCL),tapcell))
$(eval $(call do-step,2_4_floorplan_pdn,$(RESULTS_DIR)/2_3_floorplan_tapcell.odb $(PDN_TCL),pdn))
$(eval $(call do-copy,2_floorplan,2_4_floorplan_pdn))
```

do-step 接三个关键参数：子步骤名、依赖文件列表、要执行的脚本名（不带 .tcl 后缀）。宏展开后生成两样东西：一条文件规则，目标是 `$(RESULTS_DIR)/2_1_floorplan.odb` 加同名 `.sdc`，依赖是上一步产物和用到的库文件；一条无条件的 `do-2_1_floorplan` 目标，配方就一句 `$(SCRIPTS_DIR)/flow.sh 2_1_floorplan floorplan`。整套调度因此天然获得 make 的增量逻辑：产物文件比依赖新就跳过，你改了某个输入文件，从它往后的整条链自动重跑；想无条件重跑某步，用 do- 前缀目标。Makefile 注释里还专门写了公开的阶段级入口是 do-floorplan、do-place、do-cts、do-grt、do-route、do-finish，并且解释了为什么没有 do-synth：在 Bazel 环境里合成总是随调用重建。

单个子步骤跑起来的完整旅程值得看一遍，因为所有排查都绕不开它。flow.sh 的核心就几行：

```bash
export STEP_NAME="$1"
export STEP_TCL="$SCRIPTS_DIR/$2.tcl"

eval "$OPENROAD_EXE $OPENROAD_ARGS -exit \"$SCRIPTS_DIR/noop.tcl\"" \
  >"$LOG_DIR/$1.tmp.log" 2>&1

eval "$RUN_CMD --log \"\$log\" --append --tee -- $OPENROAD_CMD" \
  '-no_splash "$SCRIPTS_DIR/run_step.tcl" -metrics "$LOG_DIR/$1.json"'
```

它先把 STEP_NAME 和 STEP_TCL 设成环境变量，然后跑两次 OpenROAD：第一次执行 noop.tcl，只为把版本头和初始化信息写进临时日志；第二次才是正戏，经 run_command.py 包一层日志封装（RUN_CMD 变量，负责 --log、--tee、--append），启动 openroad 进程执行 run_step.tcl。OPENROAD_CMD 展开是 `$(OPENROAD_EXE) -exit -no_init -threads $(NUM_CORES) $(OR_ARGS)`，也就是无初始化文件、限定线程数、跑完就退出的批处理模式，OR_ARGS 是留给额外参数的口子。run_step.tcl 内部更简单，一个 catch 包住 `source $::env(STEP_TCL)`，把真正的阶段脚本在 OpenROAD 进程里执行。它还有个贴心的失败机制：WRITE_ON_FAILURE 开着的时候，脚本里任何一步报错，都会先把当时的设计写成 `<步骤名>-failed.odb` 和 `.sdc` 再抛出错误，do-step 宏甚至为它生成了 `make gui_<步骤名>-failed` 快捷目标，让你直接打开失败现场看，不用重跑。脚本正常结束时 flow.sh 的 trap 把临时日志转正为 `<步骤名>.log`，所以日志目录里每个子步骤一个 log、一个 json 指标文件，名字完全可预测。

第二块是变量体系，ORFS 的"配置"几乎全是 make 变量，级联规则分四层，优先级从高到低：命令行传入的最优先，`make CORE_UTILIZATION=40` 直接压过一切；然后是设计的 config.mk；再然后是平台的 config.mk；最底层是 `flow/scripts/variables.yaml` 里的默认值。底层这层的机制有点意思：variables.yaml 是一份两千多行的变量文档，每个变量带描述、默认值和适用阶段，`defaults.py` 读它并生成一串 `export KEY?=value`，variables.mk 逐条执行。`?=` 的含义是"没定义过才赋值"，所以任何上层先定过的值都不会被默认值覆盖，这就是级联的实现原理。Makefile 开头 `include $(DESIGN_CONFIG)` 把设计配置拉进来，DESIGN_CONFIG 默认指向 `./designs/nangate45/gcd/config.mk`，variables.mk 再按 PLATFORM 变量的值去 include `$(PLATFORM_DIR)/config.mk`。看默认设计 gcd 的 config.mk 全文，一共就这么点东西：

```makefile
export DESIGN_NAME = gcd
export PLATFORM    = nangate45

export VERILOG_FILES = $(DESIGN_HOME)/src/$(DESIGN_NAME)/gcd.v
export SDC_FILE      = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NAME)/constraint.sdc
export ABC_AREA      = 1

# Adders degrade GCD
export ADDER_MAP_FILE :=

export CORE_UTILIZATION ?= 55
export PLACE_DENSITY_LB_ADDON = 0.20
export TNS_END_PERCENT        = 100
export GPL_PLACE_IOS          = 1
export SYNTH_REPEATABLE_BUILD ?= 1

# This needs a smaller pitch to accomodate a small block
export PDN_TCL ?= $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NAME)/grid_strategy-M1-M4-M7.tcl
```

两个必填变量 DESIGN_NAME 和 PLATFORM 缺一个 variables.mk 就直接报错；VERILOG_FILES 和 SDC_FILE 指向上面章节讲过的输入文件；CORE_UTILIZATION 55 是说核心利用率给 55%，留给布线喘气的空间；PLACE_DENSITY_LB_ADDON 给布局密度下限加码；TNS_END_PERCENT 和 GPL_PLACE_IOS 是引擎行为开关；SYNTH_REPEATABLE_BUILD 保证综合结果可复现；PDN_TCL 把这个设计的电源网格策略指到专属脚本，注释里说了原因，这个小块要用更小间距的电源条。注意有的用 `=` 有的用 `?=`：`?=` 的行（CORE_UTILIZATION）表示"设计给了建议值，但你想覆盖请便"，`=` 的行是设计定死的。平台侧的 config.mk 是另一个画风，sky130hd 的那份列的全是工艺资产：TECH_LEF、SC_LEF、LIB_FILES、GDS_FILES 指向上一章讲的那些库文件，DONT_USE_CELLS、FILL_CELLS 给出特殊用途单元名单，TIEHI_CELL_AND_PORT、TIELO_CELL_AND_PORT 指定接死电平用哪个单元的哪个脚，PDN_TCL、GLOBAL_CONNECT_TCL、TAPCELL_TCL、FASTROUTE_TCL 指向平台级策略脚本，MIN_ROUTING_LAYER、MAX_ROUTING_LAYER 限定布线层范围，RCX_RULES、FILL_CONFIG、KLAYOUT_TECH_FILE 服务收尾签核。变量怎么进 Tcl 脚本上一部分讲过：make 全部 export 成环境变量，脚本里 `$::env(变量名)` 读。还有两个配套机制值得知道：每个阶段脚本开头会调 `erase_non_stage_variables`，按 variables.yaml 里的 stages 字段把不属于当前阶段的环境变量清掉，防止变量串味；调试时 `make print-CORE_UTILIZATION` 能打印任何变量的最终生效值（variables.mk 里定义了万能的 `print-%` 目标），`make vars` 则把全部变量 dump 到 objects 目录。

第三块是产物目录。所有输出都落在 flow 工作目录下的四个目录里，每个目录内部按平台名、设计名、variant 名三级分层，比如 `logs/nangate45/gcd/base/`。logs 放每步的 .log 和 .json 指标，reports 放引擎输出的报告（拥塞、DRC、时序汇总），results 放各阶段 .odb/.sdc 检查点和最终产物，objects 放派生的技术文件比如 KLayout 配置。第三级 variant 默认叫 base，由 FLOW_VARIANT 变量控制，想做参数扫描实验就给每次跑换个 variant 名，产物互不覆盖。排查问题的固定动作从此有了坐标：哪步挂了，去 logs 找同名 .log；想看中间结果，`make gui_<步骤名>` 直接开图形界面加载对应 .odb。

最后汇总高频命令。跑全程 `make`；只跑到某阶段 `make floorplan`、`make place`、`make route`；无条件重跑某阶段 `do-floorplan` 这类；看图 `gui_floorplan`、`gui_place`、`gui_cts`、`gui_route`、`gui_final`，任意产物文件还有 `gui_<文件名>` 的通用形式，不要图形界面就用 `open_<阶段>` 进 Tcl 交互；复现问题打包给别人用 `make <脚本名>_issue`，比如 `make global_route_issue`，它调 util 里的 makeIssue.py 把脚本、输入、环境收进一个 tar 包；收尾验证 `make drc`、`make lvs`、`make gds`；清理时注意 make clean 被故意禁用了，会提示你用 `clean_synth`、`clean_floorplan` 这些分阶段目标或者 clean_all、nuke。这些目标全部真实定义在 flow/Makefile 和 flow/util/utils.mk 里，翻一遍这两个文件，ORFS 就没有秘密了。

## 术语与源码对照

**阶段目标**（synth 到 finish 六个）与**子步骤**（2_1_floorplan 这类带编号的步骤）是两级调度单位；**do- 目标**是无条件重跑入口；**检查点**指 results 目录里的 .odb/.sdc；**variant** 是产物隔离的第三级目录名；**issue 打包**是把某步的完整复现环境压成 tar 包的机制。源码对照：总调度与 do-step 宏在 `workspace/repos/OpenROAD-flow-scripts/flow/Makefile`，子步骤执行封装在 `flow/scripts/flow.sh` 和 `flow/scripts/run_step.tcl`，日志封装在 `flow/scripts/run_command.py` 与 `flow/util/`；变量基础设施在 `flow/scripts/variables.mk`，默认值文档在 `flow/scripts/variables.yaml` 由 `flow/scripts/defaults.py` 生效，阶段变量清理在 `flow/scripts/util.tcl` 与 `flow/scripts/non_stage_variables.py`；设计配置示例 `flow/designs/nangate45/gcd/config.mk`，平台配置示例 `flow/platforms/sky130hd/config.mk`；issue 打包机制在 `flow/util/utils.mk` 与 `flow/util/makeIssue.py`。下一章我们跟着一条 make 命令，把六个阶段的脚本逐个拆开。
