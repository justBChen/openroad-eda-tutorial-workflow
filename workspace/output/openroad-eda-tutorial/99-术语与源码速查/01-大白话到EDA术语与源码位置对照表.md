# 大白话到 EDA 术语与源码位置对照表

这是全书的速查总表，按主题分组：先是"大白话到术语"的对照，然后是模块、命令归属、文件产物、错误码的速查，最后是本版本与旧资料常见说法的差异勘误。所有路径以教程基线为准：OpenROAD 提交 `aa1e171b`（模块在顶层 `openroad/` 目录），ORFS 提交 `e6d1da77`（主干在 `flow/`），OpenSTA 子模块提交 `480a5f4e`（挂在 `openroad/sta`）。

## 一、大白话到术语

| 大白话说法 | 标准术语 | 一句话真实含义 |
|---|---|---|
| 推电荷的劲儿 | voltage 电压 | 电势差，芯片里就是 VDD 与 GND |
| 电荷流多快 | current 电流 | 单位时间流过截面的电荷量 |
| 通路有多堵 | resistance 电阻 | 导体对电流的阻碍，V = I × R |
| 能存多少电荷 | capacitance 电容 | Q = C × V，芯片里主要是寄生电容 |
| 充一次电要多久 | RC delay RC 延迟 | τ = R × C，门延迟和线延迟的物理来源 |
| 供电一路走一路掉压 | IR drop 电源压降 | 电流流过供电网络电阻造成的局部电压下降 |
| 邻线互相干扰 | crosstalk 串扰 | 耦合电容把翻转噪声注入相邻线 |
| 翻转耗的电 | dynamic power 动态功耗 | 近似 C × V² × f 乘翻转率 |
| 关不死漏的电 | leakage 漏电 | 静态功耗，工艺越先进越明显 |
| 电压控制的小开关 | MOSFET 晶体管 | 分 NMOS（高电平导通）与 PMOS（低电平导通） |
| 开关成对搭 | CMOS | 互补搭法，稳态几乎不耗电 |
| 取反的门 | inverter 反相器 | 最小逻辑单元 |
| 全 1 才出 0 | NAND 与非门 | 综合主力积木，布尔完备 |
| 预先做好的积木 | standard cell 标准单元 | 高度统一、引脚在网格上、可自动摆放 |
| 积木的劲头档位 | drive strength 驱动强度 | 同逻辑不同晶体管宽度，如 and2_1/and2_2/and2_4 |
| 会存数的门 | DFF D 触发器 | 时钟边沿采样输入并存住 |
| 全芯片统一号令 | clock 时钟 | 节拍信号，边沿触发抓取 |
| 数据要提前到 | setup time 建立时间 | 边沿前数据必须稳定的最短时间 |
| 数据别急着变 | hold time 保持时间 | 边沿后数据必须保持的最短时间 |
| 时间富余量 | slack 松弛 | required 减 arrival，负数即违例 |
| 最差富余量 / 违例总和 | WNS / TNS | worst negative slack / total negative slack |
| 号令到得有先后 | clock skew 时钟偏斜 | 时钟到达不同触发器的时间差 |
| 锁进不三不四的状态 | metastability 亚稳态 | 违反 setup/hold 后的不确定状态 |
| 号令分发网 | clock tree 时钟树 | CTS 构建的缓冲器树 |
| 画框定地盘 | floorplan 布图规划 | die/core 边界、行、轨道 |
| 大块头 IP | macro 宏单元 | SRAM 等不能随意挪动的大块 |
| 供电金属网 | PDN 电源分配网络 | rail/strap/ring/followpin/connect 五种结构件 |
| 防闩锁的钉子 | tapcell 井接触单元 | 周期性把衬底和阱接到电源轨 |
| 摆位置（草稿） | global placement 全局布局 | 连续松弛求全局优，允许重叠 |
| 摆位置（誊清） | legalization 合法化 | 吸附到 site、消除重叠 |
| 边界脚位 | pin placement 引脚摆放 | place_pins 把端口摆到 die 边界轨道 |
| 粗规划通道 | global routing 全局布线 | GCell 网格上定拓扑，输出 route guide |
| 拉真实金属线 | detailed routing 详细布线 | 定轨道、宽度、过孔，出 dbWire |
| 制造时的收电荷事故 | antenna effect 天线效应 | 长金属收集刻蚀电荷击穿栅氧，PAR/CAR 超限 |
| 填行缝的假单元 | filler cell 填充单元 | dpl 插入，保电源轨连续 |
| 填金属缝的图形 | density fill 密度填充 | fin 插入 dbFill，满足密度窗口 |
| 从几何算回 RC | parasitic extraction 寄生提取 | rcx 算真实 R/C，出 SPEF |
| 最终验收 | signoff 签核 | 用最准数据做时序/功耗/DRC/LVS 终检 |
| 几何合规检查 | DRC 设计规则检查 | 版图图形是否满足工艺规则 |
| 版图网表对不对得上 | LVS | 从 GDS 提取的连接关系与网表比对 |
| 时序合同 | SDC 约束文件 | create_clock 等 Tcl 命令写的约束 |
| 工艺角 | corner (PVT) | 工艺偏差/电压/温度的一种组合工况 |
| 查表延迟 | table lookup / LUT | Liberty 里 slew 乘负载的二维插值表 |

## 二、模块速查（openroad/ 目录）

| 模块 | 职责 | 主命令 | 关键实现文件 |
|---|---|---|---|
| odb | 设计数据库 | read_lef、read_def、read_db、write_db（ord 门面）、write_guides | include/odb/db.h、src/db/、src/lefin/、src/defin/ |
| sta | OpenSTA 时序引擎（子模块） | create_clock、report_checks、report_tns | sdc/Sdc.tcl、search/Search.cc、liberty/LibertyReader.cc |
| dbSta | sta 与 odb 适配 | read_verilog、link_design、write_verilog | src/dbSta.cc、src/dbNetwork.cc、src/dbReadVerilog.cc |
| utl | 日志与公共设施 | set_debug_level 相关、man、tee | include/utl/Logger.h、src/Logger.cpp |
| ifp | 布图初始化 | initialize_floorplan、make_rows、make_tracks、insert_tiecells | src/InitFloorplan.cc、src/InitFloorplan.tcl |
| mpl | 宏单元摆放 | rtl_macro_placer、check_macro_placement、place_macro | src/hier_rtlmp.cpp、src/clusterEngine.cpp、src/SACore*.cpp |
| pdn | 电源网络生成 | pdngen、set_voltage_domain、define_pdn_grid、add_pdn_stripe/ring/connect | src/PdnGen.cc、src/grid.h、src/straps.h |
| tap | 井接触与端帽 | tapcell、place_endcaps、place_tapcells、cut_rows | src/tapcell.cpp、src/tapcell.tcl |
| ppl | 引脚摆放 | place_pins、place_pin、write_pin_placement | src/IOPlacer.cpp、src/HungarianMatching.cpp |
| gpl | 全局布局 | global_placement、set_placer_config、cluster_flops | src/nesterovPlace.cpp、src/nesterovBase.*、src/fft.cpp |
| dpl | 详细布局合法化 | detailed_placement、check_placement、filler_placement、set_placement_padding | src/Opendp.cpp、src/NegotiationLegalizer.cpp |
| rsz | 时序与规则修复 | repair_design、repair_timing、repair_clock_inverters、buffer_ports、remove_buffers | src/Resizer.cc、src/Optimizer.cc、src/policy/、src/move/ |
| est | 轻量寄生估算 | estimate_parasitics、set_wire_rc、set_layer_rc | src/EstimateParasitics.cpp、src/EstimateParasitics.tcl |
| cts | 时钟树综合 | clock_tree_synthesis、set_cts_config、report_cts | src/TritonCTS.cpp、src/HTreeBuilder.cpp、src/TechChar.h |
| stt | Steiner 树 | （供 grt/est 内部调用） | src/SteinerTreeBuilder.cpp、src/flt/flute.cpp |
| grt | 全局布线 | global_route、report_congestion、repair_antennas、set_global_routing_random | src/GlobalRouter.cpp、src/fastroute/、src/cugr/ |
| drt | 详细布线 | detailed_route、pin_access | src/TritonRoute.cpp、src/pa/、src/ta/、src/dr/ |
| drc | DRC 引擎 FlexGC | （供 drt 内部调用，隐藏命令 check_drc） | src/gc/FlexGC.cpp |
| ant | 天线检查 | check_antennas | src/AntennaChecker.cc |
| rcx | 寄生提取 | extract_parasitics、write_spef、define_process_corner、set_extraction_rules_file | src/extmain_v2.cpp、src/netRC.cpp、src/extSpef.cpp |
| fin | 密度填充 | density_fill | src/Finale.cpp、src/DensityFill.cpp |
| psm | IR drop 分析 | analyze_power_grid | src/pdnsim.cpp |
| gui | Qt6 图形界面 | gui::show、gui::focus_net、gui::show_worst_path | src/mainWindow.cpp、src/renderThread.cpp、src/gui.i |
| web | 绘图核心与浏览器查看器 | （设备无关层） | include/web/core.h、src/heatMapCore.cpp |
| syn | 集成综合 | sv_elaborate、synthesize | src/（SYNTH_USE_SYN=1 时 ORFS 用） |
| 其他 | pad(IO 环)、cgt(时钟门控)、rmp(逻辑重组)、cut(逻辑切割)、par(划分)、dft(可测性)、upf(低功耗意图)、pex/fsv(场求解提取)、dst(分布式)、wmk(水印)、ram(实验)、exa(样例) | | |

## 三、命令归属易错速查

| 命令 | 真实归属 | 常见误认 |
|---|---|---|
| pin_access | drt（TritonRoute.tcl） | 误认 grt |
| repair_antennas | grt（GlobalRouter.tcl + RepairAntennas.cpp） | 误认 ant |
| check_antennas | ant（AntennaChecker.tcl） | 与 repair 混淆 |
| write_guides | odb（src/swig/tcl/odb.tcl，dbBlock::writeGuides） | 误认 grt |
| estimate_parasitics | est（EstimateParasitics.tcl） | 误认 rsz |
| repair_clock_inverters | rsz（Resizer.cc） | 误认 cts |
| set_wire_rc | est | 误认 cts |
| repair_setup / repair_hold | 已合并为 repair_timing -setup / -hold（rsz） | 旧独立命令不存在 |
| buffer_design、resize | 不存在 | 旧资料说法 |
| remove_padding | 不存在，设置用 set_placement_padding（dpl） | 旧资料说法 |
| report_clocks | 全仓库无此命令 | 旧资料说法 |
| hierarchical_macro_placement | 已改名 rtl_macro_placer（mpl） | 旧命令名 |
| filler_placement | dpl（Opendp.tcl） | 误认 fin |
| density_fill | fin（finale.tcl） | 与 filler 混淆 |
| write_abstract_lef | ord 门面（OpenRoad.tcl），实现在 odb lefout | 误认 rcx |
| global_connect / add_global_connection | ord 层（OpenRoad.tcl） | 误认 pdn |

## 四、文件与产物速查

| 扩展名/文件 | 格式 | 生产者 | 消费者 |
|---|---|---|---|
| .tlef / 工艺 LEF | 文本几何规则 | 平台提供 | odb lefin 建成 dbTech |
| 单元 LEF（merged.lef） | 文本单元抽象 | 平台提供 / write_abstract_lef | odb lefin 建成 dbMaster |
| .lib（Liberty） | 文本行为模型 | 平台提供 / write_timing_model | OpenSTA LibertyReader |
| .v（Verilog） | 文本网表 | Yosys / write_verilog | read_verilog + link_design |
| .rtlil | Yosys 中间表示 | synth_canonicalize | synth.tcl |
| .sdc | Tcl 约束 | 设计目录 / write_sdc | read_sdc（OpenSTA） |
| .odb | 二进制数据库快照 | write_db（各阶段检查点） | read_db、GUI、外部工具 |
| .def | 文本版图交换 | write_def（DefOut） | read_def（defin）、KLayout |
| .spef | 文本寄生 RC | rcx write_spef | sta read_spef |
| route.guide | 布线引导 | write_guides | drt read_guides |
| .gds | 二进制制造图形 | KLayout def2stream.py 合成（6_1_merged.gds 到 6_final.gds）；单元库自带 | 流片、DRC/LVS |
| .cdl | LVS 网表 | cdl.tcl | klayout_lvs.py |
| .lyrdb / .lvsdb | DRC/LVS 报告 | klayout_drc.py / klayout_lvs.py | KLayout 查看 |
| <步骤>.log / .json | 日志与指标 | flow.sh + run_command.py + utl metric | 人与 CI |
| <阶段>_<when>.rpt | 指标报告 | report_metrics.tcl | 时序/功耗体检 |
| congestion.rpt 系列 | 拥塞报告 | global_route -congestion_report_file | 拥塞排查 |
| rcx_patterns.rules | RC 查找规则 | 平台提供 / gen_rcx_model | rcx set_extraction_rules_file |
| fill.json | 密度填充规则 | 平台提供 | fin density_fill -rules |

## 五、高频错误码速查

| 错误码 | 含义 | 第一反应 |
|---|---|---|
| DPL-0027 | 设计里没有 row | floorplan 没跑或输入读错 |
| PPL-0021 / PPL-0023 | 布线轨道缺失 | make_tracks 产物没有 |
| GPL-0169 | -place_ios 与 -skip_io 互斥 | 参数拼装冲突 |
| GRT-0116 | 拥塞无法收敛 | -allow_congestion 或降利用率 |
| DRT-0509 / DRT-0510 | 废弃的层限制参数 | 改 set_routing_layers |
| DRT-0626 | guide 缺失或损坏 | 查 5_1 产物 |
| FIN-0007 | density_fill 缺 -rules | 补 FILL_CONFIG |
| RCX-0520 | set_extraction_rules_file 之前没读工艺 LEF | 先 read_lef |
| ANT-0011 | 废弃的 -report_violating_nets | 用 -report_file |
| ORD-0105 | Python 侧 OpenRoad 实例已销毁 | 保持 Tech 对象存活 |

## 六、本版本与旧资料差异勘误

| 旧资料常见说法 | 本基线真实情况 |
|---|---|
| 模块在 src/ 下（src/odb、src/gpl） | 全部在顶层 openroad/ 下 |
| CMake 构建（cmake .. && make） | Bazel-only，bazelisk build //:openroad，根 CMakeLists.txt 只剩报错 |
| makeCmd/defineCmd 宏注册命令 | SWIG %inline 生成 <Module>_Init 加 .tcl 包装 |
| OpenSTA 的 PathVertex、CheckSetupHold 类 | 已删除，检查逻辑在 search/CheckTiming.cc 与 PathEnd 层次 |
| create_corner / create_mode 多工况命令 | 改为 define_scene 加 define_analysis_corner |
| flow/config.mk 集中配置 | 不存在，配置在 flow/Makefile、scripts/variables.mk、scripts/variables.yaml、平台与设计两级 config.mk |
| 合成产物 1_1_yosys.v | 现在是 1_1_yosys_canonicalize.rtlil 加 1_2_yosys.v 两级 |
| IO 摆放在 floorplan（2_2_floorplan_io） | 移到 place 阶段 3_2_place_iop |
| dpl 用 Abacus 合法化 | 默认 NegotiationLegalizer（NBLG），diamondDPL 仅 -use_diamond_legalizer |
| gpl 线长用 logsumexp 模型 | 本版本是 WA（weighted average）模型 |
| gpl 时序驱动直连 sta | slack 数据经 rsz::Resizer 中转 |
| Python 侧 import odb | 包形态是 openroad.odb，顶层对象 from openroad import Tech, Design |
| make issue 单一打包目标 | 每个脚本一个目标：make <脚本名>_issue |
| ideal 转 propagated 由 final_connect.tcl 切换 | 切换发生在 clock_tree_synthesis 内部，final_connect.tcl 只是重申 |
| 时钟网是 special net | 时钟网是普通 dbNet（SigType=CLOCK），special net 被 CTS 跳过 |

速查表到此为止。每张表的详细上下文都在对应章节里，路径写法统一为：OpenROAD 仓内相对 `workspace/repos/OpenROAD/`，ORFS 仓内相对 `workspace/repos/OpenROAD-flow-scripts/`。
