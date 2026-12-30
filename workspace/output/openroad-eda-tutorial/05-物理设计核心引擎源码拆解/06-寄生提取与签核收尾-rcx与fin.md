# 寄生提取与签核收尾：rcx 与 fin

详细布线跑完，每根线的真实几何都躺在数据库里了，但之前所有时序报告用的线延迟都还是估的：布局阶段按 Steiner 树乘单位 RC 估，全局布线后按通道估。估算和真相的差距能到几成，签核（signoff）不能建立在这种数字上。rcx 模块的活就是把真实几何变成真实 RC：逐段算金属的电阻、算线与线、线与衬底之间的电容，结果写成 SPEF 给时序引擎做最终判定。fin 模块负责另一件制造侧的收尾事：金属密度填充。这章拆这两个模块，顺带把 ORFS 收尾阶段的完整链路走一遍，给第 05 部分收口。

rcx 的代码结构先认个门：对外的 `rcx::Ext` 类（`openroad/rcx/include/rcx/ext.h`）只是门面，持有一个 extMain 指针，真正的提取引擎是 extMain 一族。命令链四步走，全定义在 `openroad/rcx/src/OpenRCX.tcl`：`define_process_corner` 把提取用的工艺角和模型文件里的角对上号；`set_extraction_rules_file` 指定规则文件；`extract_parasitics` 执行提取；`write_spef` 写出结果。当前主线是 v2 流程，入口 `extMain::makeBlockRCsegs_v2()`（`src/extmain_v2.cpp`），内部三大步：先 SetCornersAndReadModels_v2 读入模型表，然后 makeRCNetwork_v2 遍历每个网的 dbWire 几何生成 RC 网络，最后 couplingFlow_v2（`src/extFlow_v2.cpp`）计算线间耦合电容。

生成的 RC 网络存在哪，是个值得记住的设计：不是独立的分析结构，而是直接写回 odb 的三种对象，dbRSeg 电阻段、dbCapNode 电容节点、dbCCSeg 耦合电容段，上一章 OpenDB 对象图里 block 下挂的 getCapNodes 和 getRSegs 就是它们。填充逻辑在 `src/netRC.cpp`（makeNetRCsegs 按网生成，addRSeg 加电阻段），线段合并由 `-max_res` 控制，默认 50 欧姆，小于这个值的相邻段合并成一段，免得 RC 网络碎得没法算；合并会在实例引脚、块端口和线网分支处停下，保证拓扑正确。相邻几何的空间搜索靠 `include/rcx/grids.h` 的 Grid 和 GridTable 结构。时序引擎随后 `read_spef` 或者直接从 db 里读这组对象做延迟计算，SPEF 文件本身的格式第 02 部分拆过了，写出实现是 `src/extSpef.cpp` 的 extSpef 类。

规则文件是 rcx 的知识来源，sky130hd 平台那份 `flow/platforms/sky130hd/rcx_patterns.rules` 真实内容长这样：

```text
DIAGMODEL ON
LayerCount 6
DensityRate 1  0
DensityModel 0
Metal 1 RESOVER
WIDTH Table 1 entries:  0.17
Metal 1 RESOVER 0
DIST count 55 width 0.17
0 0 0 0.0681705
0.31 0.31 0 0.0681705
...
END DIST
Metal 1 OVER
WIDTH Table 1 entries:  0.17
Metal 1 OVER 0
DIST count 12 width 0.17
0.17 8.61372e-05 9.44952e-06 0.0340853
...
```

组织方式是"层加上下文"分块：RESOVER 是同层电阻加对下电容的场景，OVER n、UNDER n、DIAGUNDER n 分别描述上方第 n 根邻线、下方、斜下方的耦合场景，每块先声明线宽档位（WIDTH Table），再给 DIST 查找表，每行四个数：到邻线的距离、耦合电容、对地电容、电阻，电容单位 fF/um、电阻 Ohm/um。提取时拿真实几何的层、宽度、间距去这些表里插值。解析函数 parseRules 的实现在 `src/netRC.cpp`，底层分词器 Parser 在 `src/parse.cpp`，建出的模型表是 extRCModel 类（`include/rcx/extRCap.h`）。这些表哪来的？两条路：`gen_rcx_model` 命令能从一批参考 SPEF 反推规则文件（实现在 `src/extRCmodel.cpp`），或者用 fsv 场求解器对典型图形做物理级电容求解再生成。extract_parasitics 还有几个实用参数：`-coupling_threshold` 默认 0.1fF，小于它的耦合电容忽略不计；`-context_depth` 默认 5，算耦合时看邻层上下五层的上下文；`-lef_rc` 和 `-lef_res` 直接用 LEF 层的粗数据跳过规则表；`-no_merge_via_res` 不把过孔电阻并进相邻线段。

fin 模块解决制造约束：工艺要求每层金属的覆盖率落在一个窗口里，太稀会影响化学机械抛光的均匀性，太密也违反规则，所以要在空隙里插入不带任何电气连接的浮动填充图形。命令就一条 `density_fill -rules fill.json`（定义在 `openroad/fin/src/finale.tcl`，规则文件必给，缺了报 FIN-7），可选 `-area` 限定区域，缺省填整个 core。实现链路：`fin::Finale::densityFill()`（`src/Finale.cpp`）转给 `DensityFill` 类（`src/DensityFill.h`），loadConfig 读 JSON、fillLayer 逐层生成、fill 落库，落库动作是 `odb::dbFill::create`（DensityFill.cpp 里），注意生成的是 dbFill 对象，不是线网也不是实例，上一章对象图里 dbBlock 的 getFills 就是它们；模块里那个 Graphics 类只负责在 GUI 上画调试色块，跟填充本身无关。sky130hd 的 `fill.json` 按层组织：met1 到 met5 每层给出方向、GDS 层号、到 die 边界的留白，加一个 non-opc 块列出填充矩形的尺寸档数组（met1 是 2.00、1.00、0.58、0.3 微米四档）、块间距 space_to_fill 和到已有图形的间距 space_to_non_fill（met1 分别是 0.3 和 3 微米），met5 只有 3.00 一档；密度目标不是显式百分比，靠多档尺寸往空隙里回填自然达成，outline 用 237 层画边界。还要再强调一次两种填充的区别：5_3 的 filler_placement（dpl 模块）插的是有电源轨连接的实体单元、填的是行内空隙；6_1 的 density_fill（fin 模块）插的是纯几何图形、填的是金属层空隙，两回事，日志别混着看。

配角三位一句话交代：est 的 `estimate_parasitics` 是流程前中期的轻量估算（按位置建 Steiner 树乘系数），`set_wire_rc` 给它配单位 RC，平台 setRC.tcl 里 signal 和 clock 各一套；pex 是另一条 2.5D 提取路线（build_pex_model、extract_pex 命令），用 fsv 场求解器算的电容表建近似模型；fsv 自己则是浮动随机游走的静电场求解器（read_itf 读工艺交叉层文件）。主线签核用 rcx，这三位在特定场景补位。

ORFS 的收尾链路把所有零件串起来，`flow/scripts/final_outputs.tcl` 的真实序列：先 deleteRoutingObstructions 清掉临时布线阻挡，`write_def` 出 6_final.def，`write_verilog` 带 -remove_cells 参数出 6_final.v（剔除纯物理单元）；然后走不做形式验证就跳过的 LEC 分支；接着是寄生提取段，做不做由 util.tcl 里的 final_extracts_parasitics 判定，条件是平台配了 RCX_RULES 且没跳过详细布线，为真就执行 define_process_corner、set_extraction_rules_file、extract_parasitics、write_spef 出 6_final.spef、再 read_spef 读回，为假就退回 estimate_parasitics 估算；IR drop 分析同样挂在为真的分支里，read_spef 读回最准的 RC 之后，对 PWR_NETS_VOLTAGES 和 GND_NETS_VOLTAGES 里的每根电源网做 analyze_power_grid 静态分析（psm 模块，error_file 出违例报告，两个电压变量没配的话这一小步会打印跳过提示），write_endpoint_slack 把每个时序端点的 slack 写成 JSON，report_metrics 6 finish 汇总指标。GDS 合流、DRC、LVS 三个 make 目标在第 02、03 部分讲过：def2stream.py 驱动 KLayout 把 DEF 和单元 GDS 合成 6_1_merged.gds 再复制成 6_final.gds，klayout_drc.py 和 klayout_lvs.py 分别出 6_drc.lyrdb 和 6_lvs.lvsdb 报告，LVS 用的 CDL 网表由 cdl.tcl 产出。还有 generate_abstract.tcl 这条支线：把做完成的块写成 abstract LEF 加时序模型 .lib，供上层设计当宏单元用，底层的 write_abstract_lef 实现在 odb 的 lefout 里（`openroad/odb/src/lefout/lefout.cpp` 的 writeAbstractLef），命令包装在 `openroad/OpenRoad.tcl`。测试样例：`openroad/rcx/test/gcd.tcl` 读 DEF 提取后 write_spef 与 gcd.spefok 黄金文件逐字比对，`openroad/fin/test/gcd_fill.tcl` 填充后写 DEF 与 gcd_fill.defok 比对。

至此，从 RTL 进、GDS 出的每一站都拆完了。回头看看你手里有什么：一套能跑通的流程，一张每个阶段数据库长什么样的地图，十来个引擎的算法骨架和源码入口。第 06 部分把"看懂"变成"动手"。

## 术语与源码对照

**寄生提取**（parasitic extraction，PEX/RCX）是从真实几何算 R 和 C；**SPEF** 是提取结果的交换格式；**规则文件**（rules file）是层加上下文的 RC 查找表；**耦合电容**（coupling cap）是线间电容，落在 dbCCSeg；**密度填充**（density fill）是满足金属覆盖率窗口的浮动图形，落在 dbFill；**签核**（signoff）是用最准数据做最终确认的总称；**LEC**（逻辑等价性检查）验证网表变换前后功能一致；**abstract LEF** 是块级设计的抽象封装。源码对照：rcx 门面 `workspace/repos/OpenROAD/openroad/rcx/include/rcx/ext.h`，引擎 `src/extmain_v2.cpp`、`src/netRC.cpp`、`src/extFlow_v2.cpp`，规则解析 `src/parse.cpp`，SPEF 写出 `src/extSpef.cpp`，命令 `src/OpenRCX.tcl`；fin 命令 `openroad/fin/src/finale.tcl`，实现 `src/Finale.cpp` 与 `src/DensityFill.cpp`；est 命令 `openroad/est/src/EstimateParasitics.tcl`；ORFS 收尾 `flow/scripts/final_outputs.tcl`、`final_report.tcl`、`density_fill.tcl`、`generate_abstract.tcl`，规则文件 `flow/platforms/sky130hd/rcx_patterns.rules` 与 `fill.json`，GDS 与 DRC/LVS 工具在 `flow/util/`。
