# 版图与寄生参数文件：DEF、ODB、SPEF 与 GDSII

前两章讲的 LEF、Liberty、Verilog、SDC 都是"输入侧"的文件，这一章讲流程运转起来之后在中间和末端流转的四种格式：DEF、ODB、SPEF、GDSII。第一次见的人容易犯晕：明明都是同一个设计，怎么一会儿 .def 一会儿 .odb 一会儿 .spef？想通就不晕了：同一份设计数据，在不同场合需要不同的投影。工作状态要快，用二进制；跟别的工具交换要通用，用文本；算时序要寄生参数，用 SPEF；交给工厂要制造图形，用 GDSII。一个个来。

DEF 是 Design Exchange Format，文本格式的版图描述。跟 Verilog 网表正好互补：网表记录"谁连谁"，DEF 记录"所有东西在哪、多大、怎么走线"。OpenROAD 仓库的 `openroad/rcx/test/gcd.def` 是一份真实的 gcd 设计版图（sky130hs 平台），拿它逐段看。头部声明格式版本和单位：

```text
VERSION 5.8 ;
DESIGN gcd ;
UNITS DISTANCE MICRONS 1000 ;

DIEAREA ( 0 0 ) ( 299960 300130 ) ;

ROW ROW_0 unit 9600 9990 FS DO 584 BY 1 STEP 480 0 ;
```

`UNITS DISTANCE MICRONS 1000` 和上一章 LEF 的声明一脉相承：文件里所有坐标都是整数 DBU，1 微米合 1000 个单位。`DIEAREA` 是芯片边界，这颗 gcd 大约 300 乘 300 微米。`ROW` 一行定义一条标准单元的摆放行：行名 ROW_0，用的 site 叫 unit，原点在 (9600, 9990)，方向 FS（沿 X 镜像），一行排 584 个 site，X 方向步距 480。布图规划阶段生成的就是这些行。往下三个大段是主体，各摘一条真实记录：

```text
COMPONENTS 8171 ;
- _325_ sky130_fd_sc_hs__and2b_2 + PLACED ( 152160 99900 ) N ;

PINS 54 ;
- clk + NET clk + DIRECTION INPUT + USE SIGNAL
  + PORT
     + LAYER met2 ( -70 -241 ) ( 70 242 )
     + PLACED ( 100080 299888 ) N ;

NETS 411 ;
- _000_ ( _667_ D ) ( _344_ Y )
  + ROUTED met2 ( 202320 128205 ) ( 202320 130425 )
    NEW met1 ( 202320 130425 ) ( 208080 130425 )
    NEW li1 ( 202320 128205 ) L1M1_PR_MR ;
```

COMPONENTS 段共 8171 个实例，每条记录"实例名、单元名、摆放坐标、朝向"，朝向 N 是正常，FS 是镜像，跟 LEF 里 SYMMETRY 声明的能力对应。PINS 段是芯片对外的端口，除了连到哪根网，还带端口的物理形状：clk 脚在 met2 层上有个矩形，位置钉在 (100080, 299888)。NETS 段最有看头：先列连接关系，`_000_` 这根网连着实例 `_667_` 的 D 脚和 `_344_` 的 Y 脚；然后是 ROUTED 几何，这根线从 met2 层的一段起步，NEW 表示换一段继续走，中间出现的 `L1M1_PR_MR` 是过孔名，引用工艺 LEF 里的过孔规则定义。到布线完成为止，整颗芯片的每一根线都以这种方式记录在案。DEF 的读写由 odb 负责：读入是 `openroad/odb/src/defin/` 的 defin 类（还分 DEFAULT、FLOORPLAN、INCREMENTAL 几种读取模式），写出是 `src/defout/` 的 DefOut 类，默认按 DEF 5.8 版本写，`read_def` 和 `write_def` 命令定义在 `openroad/OpenRoad.tcl`。ORFS 收尾时写出的 `6_final.def` 就是给 KLayout 这类外部工具看的通用格式。

那 .odb 又是什么？它是 OpenROAD 自己的二进制数据库文件，内容就是内存里那套 dbDatabase 对象的完整序列化。为什么明明有 DEF 还要自己搞一个格式：一来文本解析慢，几万个实例的 DEF 读写要花时间，而 ORFS 每个子步骤都要存一次检查点、下一步再读回来，二进制快得多；二来 DEF 是交换格式，装不下工具运转中的全部状态，odb 文件则把数据库里所有对象原样保存。实现上就是 `dbDatabase::write` 和 `dbDatabase::read` 两个函数（`openroad/odb/src/db/dbDatabase.cpp`），文件开头写两个魔数，字节展开正好是 "ATHE" 和 "NADB" 两段，后面跟 schema 版本号（当前 minor 版本 146），读的时候先验魔数再验版本，版本不对直接拒绝，避免新写的文件被旧代码错读。Tcl 侧命令是 `read_db` 和 `write_db`。你在 ORFS 的 results 目录里看到的 `1_synth.odb`、`3_place.odb`、`6_final.odb` 这一串，全是同一个数据库在不同阶段的快照，这也是"任何阶段可以单独重跑"的底气所在。

SPEF 是 Standard Parasitic Exchange Format，IEEE 1481 标准，专门记录提取出来的寄生参数。第 01 部分讲过，导线的电阻电容决定延迟，布线完成后 rcx 模块从真实几何里把它们算出来，算的结果总得有个存放格式，就是 SPEF。看 `openroad/rcx/test/gcd.spefok` 的真实内容，先是头部：

```text
*SPEF "ieee 1481-1999"
*DESIGN "gcd"
*PROGRAM "OpenROAD"
*T_UNIT 1 NS
*C_UNIT 1 PF
*R_UNIT 1 OHM

*NAME_MAP
*57 _000_
*58 _001_
```

单位声明清楚：时间纳秒、电容皮法、电阻欧姆。`*NAME_MAP` 是名字压缩表，后文用 *57 这样的编号代替冗长的网名，文件能小不少。主体是一根网一个 `*D_NET` 块：

```text
*D_NET *2 0.00535911
*CONN
*P req_msg[0] I
*I *602:B I *D sky130_fd_sc_hs__nand2_1
*CAP
1 req_msg[0] 0.000977945
2 *602:B 0
3 *2:14 0.00138779
4 *2:10 0.00167498
*RES
1 req_msg[0] *2:5 3.49693
```

`*D_NET *2 0.00535911` 声明一根网，后面的数是它的总电容。`*CONN` 列这根网连到谁：`*P` 是芯片端口，`*I` 是实例引脚，req_msg[0] 这个输入端口接到一个 nand2_1 单元的 B 脚。`*CAP` 是电容节点清单，每个编号节点挂着对地电容值；`*RES` 是电阻段清单，每行把两个节点用电阻连起来。合起来，这根网被建模成一张由电阻和电容组成的小网络，时序引擎拿到它就能算出信号从驱动端到每个接收端的真实延迟，比查表加估算准得多。SPEF 的写出实现在 `openroad/rcx/src/extSpef.cpp`，命令是 `extract_parasitics` 加 `write_spef`；消费端是 OpenSTA 的 `read_spef`。ORFS 收尾脚本 `final_outputs.tcl` 里的标准动作就是：`define_process_corner`、`set_extraction_rules_file` 指向平台的 `rcx_patterns.rules`、`extract_parasitics`、`write_spef` 写出 `6_final.spef`，紧接着 `read_spef` 读回来做最终的时序和功耗报告。如果平台没配 RCX 规则文件，流程会退回用 est 模块的 `estimate_parasitics` 做估算，精度低一档但总能出报告。

最后是 GDSII，交工厂的最终图纸。它是二进制流格式，按层号组织几何图形：每个标准单元、每根线、每个过孔，都是某一层上的矩形、多边形或路径。注意 DEF 和 GDS 的分工：DEF 里只有单元实例的位置和互连线的走法，单元内部几十上百个晶体管的具体图形不在 DEF 里，而在单元库自己的 GDS 文件中（sky130hd 的是 `flow/platforms/sky130hd/gds/sky130_fd_sc_hd.gds`）。所以最终出图是一次合成：把 `6_final.def` 里的实例清单拿来，到单元库 GDS 里取出对应图形，按坐标和朝向逐个摆放进去，再把布线层的几何画上去。ORFS 里干这活的是 `flow/util/def2stream.py`，它调用 KLayout 的 Python 接口做合并，产出 `6_1_merged.gds`，再复制成最终的 `6_final.gds`，`make gds` 目标走的就是这条链。DRC 和 LVS 两道签核检查也都是在这份合成后的 GDS 上跑的。OpenROAD 自己也具备 GDS 读写能力，在 `openroad/odb/src/gdsin/` 和 `src/gdsout/`，数据挂在数据库的 dbGDSLib 对象下，但 ORFS 主流程的最终合流用的是 KLayout 这条路。

四种格式的关系可以用一句话收尾：odb 是工作时态，DEF 是通用文本交换，SPEF 是寄生参数视图，GDSII 是制造视图，同一颗芯片在工具链里以四种投影流转，每个阶段的输入输出都逃不出这四种加上前面章节的 LEF、Liberty、Verilog、SDC。

## 术语与源码对照

**DEF**（Design Exchange Format）是文本版图交换格式，含行、实例、引脚、网络几何；**ODB 文件**（.odb）是 OpenROAD 的二进制数据库快照，带 "ATHE"/"NADB" 魔数和 schema 版本；**SPEF**（Standard Parasitic Exchange Format，IEEE 1481）按网记录 RC 网络；**GDSII** 是按层组织几何图形的二进制制造格式；**DIEAREA**、**ROW**、**COMPONENTS**、**PINS**、**NETS** 是 DEF 的五个核心段；**魔数**（magic number）是文件开头的身份标识字节。源码对照：DEF 读写在 `openroad/odb/src/defin/` 与 `openroad/odb/src/defout/`，`read_def`、`write_def`、`read_db`、`write_db` 定义在 `openroad/OpenRoad.tcl`；odb 序列化在 `openroad/odb/src/db/dbDatabase.cpp`；SPEF 写出在 `openroad/rcx/src/extSpef.cpp`，提取命令在 `openroad/rcx/src/OpenRCX.tcl`；GDS 读写在 `openroad/odb/src/gdsin/` 与 `src/gdsout/`；ORFS 侧的 GDS 合流脚本是 `flow/util/def2stream.py`，收尾链路在 `flow/scripts/final_outputs.tcl`；真实样例文件是 `openroad/rcx/test/gcd.def` 和 `gcd.spefok`。
