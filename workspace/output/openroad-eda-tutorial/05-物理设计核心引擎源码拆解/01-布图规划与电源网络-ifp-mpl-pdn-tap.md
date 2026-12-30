# 布图规划与电源网络：ifp、mpl、pdn、tap

综合交出来的设计是一张悬空的图：八千个实例没有坐标，没有行，没有轨道，电源脚连名字都还没接上。floorplan 阶段的四个模块负责把物理世界立起来：ifp 画框铺行，mpl 安置大块头宏单元，tap 插衬底接触，pdn 织供电网。加上 place 阶段开头补边界引脚的 ppl，这五个模块有个共同气质：它们不做大规模全局优化，而是"创造世界"，往 odb 里写入 dbRow、dbTrackGrid、dbInst、dbSWire 这些基础设施对象，后面的布局布线引擎才有舞台。逐个拆。

ifp 的主命令是 `initialize_floorplan`，定义在手写 Tcl 文件 `openroad/ifp/src/InitFloorplan.tcl`，C++ 主体是 `ifp::InitFloorplan` 类（`openroad/ifp/src/InitFloorplan.cc`）。命令有两种互斥用法：给 `-utilization` 加 `-aspect_ratio` 加 `-core_space`，工具根据核心面积利用率反推 die 边界，核心面积除以利用率就是 die 面积，再按长宽比拆成矩形；或者直接给 `-die_area` 和 `-core_area` 坐标，两者同时给会报错。ORFS 的 floorplan.tcl 把这两种连同"读现成 FLOORPLAN_DEF"和"FOOTPRINT 封装驱动"一起做成四选一分支，gcd 走的是利用率那条。框画好（底层是 `block_->setDieArea(...)`）之后是铺行：makeRows 按 site 高度把 core 区域切成一排排 dbRow，行高就是 LEF 里 SITE 的高度，每行记录原点、朝向、site 数、步距；行有奇偶朝向（RowParity 枚举，偶数行正放奇数行翻转，相邻行的单元面对面，电源轨才能对接），还支持混合高度行（makeHybridRows，不同高度的单元混排）和多边形 floorplan（makePolygonRows，die 不是矩形时用扫描线切行），这两个能力都是 InitFloorplan 原生实现。轨道由 `make_tracks` 生成：给每一层布线层建 dbTrackGrid，pitch 和 offset 缺省直接取 LEF 层定义里的 getPitchX/Y 和 getOffsetX/Y，坐标统一吸附到制造网格。ORFS 平台的 `make_tracks.tcl`（比如 sky130hd 那份）就是逐层调 make_tracks 的脚本。ifp 还有个配角命令 `insert_tiecells`，往设计里插接死电平的 tie 单元，写库的动作是标准的 `odb::dbInst::create`。

mpl 解决的问题一眼就能看懂难点：SRAM 这类宏单元面积顶几百上千个标准单元，位置又不能像标准单元那样随便挪，摆错了会把芯片切成几块互不连通的区域，布线直接无解。它的算法叫 Hier-RTLMP，主命令是 `rtl_macro_placer`（注意不是旧资料里的 hierarchical_macro_placement，那个名字在这个版本已经不存在），定义在 `openroad/mpl/src/mpl.tcl`。算法主体 `mpl::HierRTLMP`（`openroad/mpl/src/hier_rtlmp.cpp`）分两个阶段跑：先 runMultilevelAutoclustering，由 `ClusteringEngine`（`openroad/mpl/src/clusterEngine.cpp`）从 dbModule 逻辑层次和实例网表出发，把强关联的逻辑和宏聚成一棵 PhysicalHierarchy 树，思路是利用 RTL 层次里天然的数据流结构，把"摆几十个宏"降维成"摆几个簇再递归摆簇内"；然后 runHierarchicalMacroPlacement，先粗整形（calculateChildrenTilings 把每个簇里的宏拼成近似矩形的 tiling 方案）、再细整形，最后逐层确定簇位置和宏位置。底层优化引擎是模拟退火，软宏（聚类形成的可变形矩形）和硬宏（真实宏单元）各有一套 SA 核心（SACoreSoftMacro、SACoreHardMacro，`openroad/mpl/src/SACore*.cpp`），退火目标函数由一组权重参数拼成：面积、轮廓、线长、引导、fence 约束、边界、凹口、软阻挡各占一项，全在命令参数里可调（-area_weight、-wirelength_weight 这一族）。约束方面支持 fence（把宏圈进指定区域，`-fence` 参数）、引导区（set_macro_guidance_region）、手工钉位（place_macro 直接指定某个宏的位置和朝向），摆完可以用 check_macro_placement 验收通道宽度。ORFS 侧的 macro_place_util.tcl 把一堆 RTLMP_ 前缀的环境变量翻译成 rtl_macro_placer 参数再执行，摆好的结果还会 write_macro_placement 存成可复用 Tcl，下次跑直接回放，保证可复现。

tap 模块处理一个纯 CMOS 工艺的问题。标准单元的 NMOS 坐在 P 型衬底上、PMOS 坐在 N 型阱里，衬底和阱本身是半导体材料，有电阻，如果不周期性地给它们接上 GND 和 VDD，工作时电流流过衬底产生的压降可能让寄生晶体管导通，形成低阻通路把电源短路，这个失效模式叫闩锁（latch-up），能直接烧掉芯片。解法就是每隔一段距离插一个 tapcell，它把衬底和阱用重掺杂接触钉到电源轨上。`tapcell` 命令（`openroad/tap/src/tapcell.tcl`）的核心参数就两个：`-distance` 规定最大间距，`-tapcell_master` 指定用哪个单元；sky130hd 平台的 tapcell.tcl 内容一行：`tapcell -distance 14 -tapcell_master` 加单元名变量，也就是每 14 微米一个。行的两端还要插 endcap 单元做物理收尾，新一点的流程用拆开的 `place_endcaps` 和 `place_tapcells` 两条命令，支持给四个角、四条边分别指定不同单元；`cut_rows` 在宏单元挡住的行上做切分，`tapcell_ripup` 按前缀删掉重插。C++ 主体是 `tap::Tapcell` 类（`openroad/tap/src/tapcell.cpp`），它遍历 dbRow 和已放实例，往行里 create 新的 dbInst，内部用 boost 的 rtree 空间索引按包围盒查重叠，这个"行加实例加空间索引"的代码模式在后面几个引擎里还会反复见到。

pdn 是这组模块里工程感最强的一个，它把第 01 部分讲过的供电问题落成金属。先建立它的五个结构词：rail 是标准单元行自带的供电轨，每行上下边缘那两条（LEF 的 OBS 挡住的位置）；strap 是垂直于行方向跨芯片铺设的宽金属条，通常用高层厚金属，低阻大电流；ring 是绕着 core 或宏一圈的环状 strap；followpin 是贴着行轨道铺的细条，把每行的 rail 在纵向上串起来；connect 是两层金属之间的过孔阵列，把 rail、strap、ring 焊成一张连通网。命令组照着这五个词设计，sky130hd 平台的真实配置 `flow/platforms/sky130hd/pdn.tcl` 是最短教程：

```tcl
set_voltage_domain -name {CORE} -power {VDD} -ground {VSS}

define_pdn_grid -name {grid} -voltage_domains {CORE} -pins {met5}

add_pdn_stripe -grid {grid} -layer {met1} -width {0.48} -pitch {5.44} -offset {0} -followpins
add_pdn_stripe -grid {grid} -layer {met4} -width {1.600} -pitch {27.140} -offset {13.570}
add_pdn_stripe -grid {grid} -layer {met5} -width {1.600} -pitch {27.200} -offset {13.600}
add_pdn_connect -grid {grid} -layers {met1 met4}
add_pdn_connect -grid {grid} -layers {met4 met5}
```

读一遍：先声明 CORE 电压域，VDD 和 VSS 两个网；define_pdn_grid 为这个域建一张网格定义；然后 met1 层按 5.44 微米间距铺 0.48 宽的 followpin 细条，把每行的 rail 接上；met4、met5 两个高层铺更宽更疏的 strap 大条；最后两条 add_pdn_connect 在 met1 与 met4、met4 与 met5 之间打过孔阵列，整张网从单元行的 rail 一路连通到顶层粗金属。宏单元区域另用 `define_pdn_grid -macro` 配专属网格，带 halo 参数在宏四周留白，sky130hd 按宏的朝向分了两套宏网格，R0/R180/MX/MY 一套、R90/R270 那组旋转朝向另一套。全部配置就绪后执行 `pdngen` 命令才真正生成几何，它还带 -report_only、-check_only、-ripup、-reset 这些调试开关。C++ 侧的结构与命令一一对应：总调度 `pdn::PdnGen`（`openroad/pdn/src/PdnGen.cc`）持有 VoltageDomain（记录一个域覆盖哪些 dbRow）、Grid 及其子类（CoreGrid、InstanceGrid 等，一个 grid 是 Rings、Straps、Connect 组件的容器）、Straps 家族（FollowPins 就是其中一员）。写库的路径很有代表性：findNet 找到电源网，`setSpecial()` 标记为特殊网，`odb::dbSWire::create` 建特殊线，然后每个几何组件的 writeToDb 往 dbSWire 里塞 dbBox 矩形，过孔由 Connect 的 makeVia 生成。第 04 部分讲过 dbNet 分普通线（dbWire）和特殊线（dbSWire）两套结构，PDN 全部走后者，因为电源网是规则形状阵列，不需要逐段路径表达。IR drop 为什么跟这张网的疏密有关，psm 分析时读的就是这些 dbSWire 几何。

ppl 补最后一块：芯片对外的引脚摆在哪。命令 `place_pins` 要求指定水平层和垂直层（sky130hd 是 IO_PLACER_H=met3、IO_PLACER_V=met2），把 dbBTerm 端口摆到 die 边界的轨道槽位上。算法框架清晰：Core 类把四条边划分成 section，Slots 结构在轨道网格上生成合法槽位，然后做分配优化，默认走 `ppl::HungarianMatching`（`openroad/ppl/src/HungarianMatching.cpp`），匈牙利算法求"引脚到槽位"的最小权匹配，权重是 HPWL（半周长线长，估算网长的经典代理指标），给了 `-annealing` 参数则换模拟退火。摆引脚前必须有轨道数据，不然直接报 PPL-0021 或 PPL-0023 错误，这也是它在流程里排在 floorplan 之后的原因。ORFS 里这步是 place 阶段的 3_2 子步骤（新版流程把它从 floorplan 挪了过来），io_placement.tcl 跑完还会 write_pin_placement 存一份位置记录。

走完这五个模块，数据库里已经有了完整的物理舞台：die 和 core 边界、成排的 dbRow、每层的 dbTrackGrid、钉好位置的宏、插满行的 tapcell 和 endcap、一张连通的 dbSWire 电源网、边界上就位的路引脚。下一章的布局引擎，就在这张舞台上摆几十万个主角。

## 术语与源码对照

**布图规划**（floorplan）指画框、铺行、安置宏、建电源这一组工作；**利用率**（utilization）是核心面积占 die 面积的比例；**闩锁效应**（latch-up）是衬底压降触发寄生导通的失效模式，tapcell 的存在理由；**rail/strap/ring/followpin/connect** 是电源网五种结构件；**HPWL**（半周长线长）是网长的快速估算指标；**匈牙利匹配**（Hungarian matching）是 ppl 的默认引脚分配算法；**模拟退火**（simulated annealing）是 mpl 和 ppl 备选的随机优化框架。源码对照：ifp 命令在 `workspace/repos/OpenROAD/openroad/ifp/src/InitFloorplan.tcl`、实现在 `src/InitFloorplan.cc`；mpl 命令在 `openroad/mpl/src/mpl.tcl`、算法在 `src/hier_rtlmp.cpp` 与 `src/clusterEngine.cpp`、退火在 `src/SACore*.cpp`；tap 在 `openroad/tap/src/tapcell.tcl` 与 `tapcell.cpp`；pdn 命令在 `openroad/pdn/src/pdn.tcl`、实现在 `src/PdnGen.cc` 与 `src/grid.h`、`straps.h`、`rings.h`、`connect.h`；ppl 命令在 `openroad/ppl/src/IOPlacer.tcl`、实现在 `src/IOPlacer.cpp` 与 `HungarianMatching.cpp`；ORFS 侧调用点在 `flow/scripts/` 的 `floorplan.tcl`、`macro_place_util.tcl`、`tapcell.tcl`、`pdn.tcl`、`io_placement.tcl`，平台配置在 `flow/platforms/sky130hd/` 的同名文件。
