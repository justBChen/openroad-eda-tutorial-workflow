# 工艺库与标准单元文件：LEF 与 Liberty

OpenROAD 刚启动的时候，脑子里是一片空白：它不知道这个工艺有几层金属、线宽线距是多少，也不知道 `sky130_fd_sc_hd__and2_1` 这个单元多宽多高、延迟多大。流程给它的头两份输入，就是两本"工艺说明书"：LEF 和 Liberty。工程实践里一多半的诡异报错都能溯源到这两份文件：读漏了、版本不配套、单位对不上。这一章把它们彻底拆开，用的全是 sky130hd 平台里的真实文件。

两份文件的分工可以先一句话记住：LEF 管几何，Liberty 管行为。LEF 告诉工具物理世界的规矩和每个单元占地多大、引脚在哪；Liberty 告诉工具每个单元算什么逻辑、跑多快、耗多少电。两份都不含你的设计本身，设计是后面 Verilog 和 DEF 的事。

LEF 是 Library Exchange Format 的缩写，纯文本格式。它分两类内容，工艺 LEF（tech LEF）描述制造工艺本身的规则，单元 LEF 描述每个标准单元的物理抽象。sky130hd 平台在 `flow/platforms/sky130hd/lef/` 下放了三个真实文件：`sky130_fd_sc_hd.tlef` 是工艺 LEF，`sky130_fd_sc_hd_merged.lef` 是工艺加全部单元合并成的完整版，`sky130io_fill.lef` 是 IO 填充单元的补充。平台 config.mk 里的 `TECH_LEF` 和 `SC_LEF` 两个变量分别指向前两类，流程用 `read_lef` 命令把它们喂给 OpenROAD。

先看工艺 LEF 的开头，这两段是真实内容：

```text
VERSION 5.7 ;
BUSBITCHARS "[]" ;
DIVIDERCHAR "/" ;

UNITS
  TIME NANOSECONDS 1 ;
  CAPACITANCE PICOFARADS 1 ;
  RESISTANCE OHMS 1 ;
  DATABASE MICRONS 1000 ;
END UNITS

MANUFACTURINGGRID 0.005 ;
```

`DATABASE MICRONS 1000` 这行值得停一下：它宣布 1 微米等于 1000 个数据库单位。EDA 工具内部几乎不用浮点数存坐标，而是全部换算成整数，这个整数单位就是 DBU（database unit）。sky130hd 里 1 DBU 等于 1 纳米，坐标 2300 就是 2.3 微米。整数坐标没有浮点误差，比较和哈希都快，这对动辄几千万个几何对象的数据库是刚需，odb 数据库里 `dbDatabase::getDbuPerMicron()` 存的就是这个换算率。`MANUFACTURINGGRID 0.005` 则规定所有几何坐标必须落在 5 纳米的网格上，制造端的最小对齐单位。

工艺 LEF 的主体是一层层金属的定义，摘一段 met1 的真实内容：

```text
LAYER met1
  TYPE ROUTING ;
  DIRECTION HORIZONTAL ;
  PITCH 0.34 ;
  OFFSET 0.17 ;
  WIDTH 0.14 ;
  SPACINGTABLE
     PARALLELRUNLENGTH 0
     WIDTH 0 0.14
     WIDTH 3 0.28 ;
  AREA 0.083 ;
  THICKNESS 0.35 ;
  ANTENNAMODEL OXIDE1 ;
  EDGECAPACITANCE 40.567E-6 ;
  CAPACITANCE CPERSQDIST 25.7784E-6 ;
  DCCURRENTDENSITY AVERAGE 2.8 ;
  ACCURRENTDENSITY RMS 6.1 ;
```

几乎每一行都对应后面某个引擎的输入。`TYPE ROUTING` 加 `DIRECTION HORIZONTAL` 说明这层金属专门用来布线、偏好水平走向；sky130hd 一共有六个布线层，li1、met1 到 met5，li1 很薄只在单元内部用，流程的 `MIN_ROUTING_LAYER` 和 `MAX_ROUTING_LAYER` 变量把全局布线限制在 met1 到 met5。`PITCH 0.34` 是相邻两条平行线的中心距，布线轨道网格直接从它生成，一层金属能塞多少条线由此决定。`WIDTH` 和 `SPACINGTABLE` 是线宽和间距规则，详细布线和 DRC 检查照着执行，注意间距还随平行长度变化，并排走得越长要求离得越远，这正是上一章串扰问题的规则化表达。`THICKNESS`、`EDGECAPACITANCE`、`CAPACITANCE CPERSQDIST` 给出金属厚度和单位面积、单位边缘的电容系数，布线阶段的 RC 估算和最终的 rcx 寄生提取都以它们为物理底数。`DCCURRENTDENSITY` 和 `ACCURRENTDENSITY` 是电流密度上限，超过会电迁移，属于电源分析的约束。`ANTENNAMODEL` 开头的一组属性则是天线效应检查的规则来源，布线章节会讲天线效应是什么。

再看单元 LEF，`sky130_fd_sc_hd_merged.lef` 里 and2_1 的真实片段：

```text
MACRO sky130_fd_sc_hd__and2_1
  CLASS CORE ;
  FOREIGN sky130_fd_sc_hd__and2_1 ;
  ORIGIN  0.000000  0.000000 ;
  SIZE  2.300000 BY  2.720000 ;
  SYMMETRY X Y R90 ;
  SITE unithd ;
  PIN A
    ANTENNAGATEAREA  0.126000 ;
    DIRECTION INPUT ;
    USE SIGNAL ;
    PORT
      LAYER li1 ;
        RECT 0.100000 1.075000 0.775000 1.325000 ;
        RECT 0.100000 1.325000 0.365000 1.685000 ;
    END
  END A
  （中间还有 PIN B、PIN X 与其余电源脚，此处略）
  PIN VGND
    DIRECTION INOUT ;
    SHAPE ABUTMENT ;
    USE GROUND ;
    PORT
      LAYER met1 ;
        RECT 0.000000 -0.240000 2.300000 0.240000 ;
    END
  END VGND
  OBS
    LAYER li1 ;
      RECT 0.000000 -0.085000 2.300000 0.085000 ;
      RECT 0.000000  2.635000 2.300000 2.805000 ;
    ...
  END
END sky130_fd_sc_hd__and2_1
```

在 LEF 的术语里一个标准单元叫一个 MACRO。`CLASS CORE` 表明它是核心逻辑单元；`SIZE 2.3 BY 2.72` 是占地尺寸，单位微米；`SITE unithd` 指定它必须坐在名为 unithd 的格子系统上，布图规划阶段生成的一行行摆放位置就是用 site 铺出来的，单元高度 2.72 微米正好是 unithd 行高的整数倍，这就是"标准单元高度统一"的落地形式。`SYMMETRY X Y R90` 声明单元可以沿 X 轴、Y 轴翻转和旋转 90 度使用，详细布局的镜像优化靠它省线长。`PIN A` 一段描述输入引脚：电气方向、用途、还有 `PORT` 里引脚在 li1 层上的真实矩形几何，布线器要把线精确接到这些矩形上；`ANTENNAGATEAREA 0.126` 记录这个脚连着的晶体管栅极面积，天线检查用它算比例。这里有两样东西要放在一起看。真正的电源轨是 VGND 和 VPWR 这两个引脚：注意 VGND 带着 `SHAPE ABUTMENT`、`USE GROUND`，met1 层的矩形横跨单元整个 2.3 微米宽度、贴着下边缘，VPWR 对称地贴着上边缘。ABUTMENT 的意思是"对接"，行与行紧挨着排时，上下单元在 met1 上的轨首尾相接，天然连成连续的供电线，上一章说的"标准单元上下边缘是电源轨"在数据里就是这个样子。`OBS` 则是 obstruction（阻挡区）：声明单元内部哪些区域禁止外部布线穿过，头两条 li1 矩形盖住的正是轨上下的地盘，不让信号线来抢。

注意 LEF 里没有的东西：没有晶体管、没有逻辑功能、没有延迟。它是单元的抽象名片，专供摆放和布线使用，真正的版图细节留在 GDS 里，行为细节在 Liberty 里。

Liberty 文件扩展名 `.lib`，也是纯文本，sky130hd 的主力文件是 `flow/platforms/sky130hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib`。库头部的真实声明：

```text
library ("sky130_fd_sc_hd__tt_025C_1v80") {
    delay_model : "table_lookup";
    time_unit : "1ns";
    voltage_unit : "1V";
    current_unit : "1mA";
    leakage_power_unit : "1nW";
    capacitive_load_unit(1.0000000000, "pf");
    nom_process : 1.0000000000;
    nom_temperature : 25.000000000;
    nom_voltage : 1.8000000000;
```

`delay_model : "table_lookup"` 是全书要反复出现的关键词：延迟不靠公式现场算，靠查预先做好的表。`nom_process`、`nom_temperature`、`nom_voltage` 三个标称值 1.0、25 摄氏度、1.8 伏，和文件名里的 tt_025C_1v80 完全对应，这就是工艺角（corner）：同一批晶体管，制造有快慢偏差，工作温度有高低，供电电压有浮动，三种因素组合出不同工况，单元在每种工况下的延迟功耗都不一样。一份 .lib 只描述一个工艺角，签核时要拿多个角分别验时序，sky130hd 平台默认只带了这一个典型角（typical）。

单元本体长这样，还是 and2_1，摘录真实内容：

```text
cell ("sky130_fd_sc_hd__and2_1") {
    area : 6.2560000000;
    pg_pin ("VPWR") { ... }
    pg_pin ("VGND") { ... }
    pin ("A") {
        capacitance : 0.0014620000;
        direction : "input";
        rise_capacitance : 0.0014920000;
        fall_capacitance : 0.0014310000;
    }
    pin ("X") {
        direction : "output";
        function : "(A&B)";
        timing () {
            cell_rise ("del_1_7_7") {
                index_1("0.0100000000, 0.0230506000, 0.0531329000, 0.1224740000, 0.2823110000, 0.6507430000, 1.5000000000");
                index_2("0.0005000000, 0.0013054700, 0.0034084900, 0.0088993300, 0.0232356000, 0.0606665000, 0.1583960000");
                values( 7 行 7 列的延迟矩阵，首格 0.0794242000 );
            }
            cell_fall ("del_1_7_7") { ... }
        }
    }
}
```

几个数字正好把前几章的知识串起来。`area : 6.256` 恰好等于 LEF 里 2.3 乘 2.72，两份文件描述的是同一个物理实体，一份给几何一份给行为，数据必须配套。`pg_pin` 是电源地引脚，VPWR、VGND 加上衬底接触 VNB、VPB，对应 LEF 里 OBS 挡住的那两条轨。`pin A` 的 `capacitance : 0.001462`，单位皮法，也就是 1.46 飞法，这是上一章 RC 延迟里 C 的真身：前一级的晶体管给这一级的输入电容充电，充多久就是延迟。`pin X` 的 `function : "(A&B)"` 是逻辑函数的权威出处，综合工具靠它做映射，形式验证靠它比对网表等价性。

重头戏是 `timing` 块。`cell_rise` 描述输出上升的延迟，用的模板叫 `del_1_7_7`，7 乘 7 的表：`index_1` 是输入信号转换时间（slew）的 7 个采样点，单位纳秒；`index_2` 是输出端负载电容的 7 个采样点，单位皮法；`values` 是对应的延迟矩阵。使用方法是二维插值：时序引擎算出某个门的实际输入 slew 和实际负载电容，在表里找到夹住它的四个采样点，插出延迟值。为什么用查表不用公式：晶体管充放电是强非线性的物理过程，代工厂用 SPICE 电路仿真在真实工艺模型上把各种输入输出条件扫一遍，量出来的数据就是这个表，比任何解析公式都准。真实数值感受一下量级：负载 0.0005 皮法、slew 0.01 纳秒时延迟约 0.079 纳秒，负载涨到 0.158 皮法时延迟涨到 1.12 纳秒左右，负载电容翻三百倍，延迟翻十几倍，这就是"给大电容充电慢"的直观数字。setup 和 hold 约束也是同样的查表机制，用库里 `constraint_3_0_1`、`vio_3_3_1` 这些模板；功耗有 `power_lut_template` 的表；库文件里连输出电流波形模板 `driver_waveform_template` 都有，供更精确的延迟计算用。

这两类文件在工具链里的消化路径也值得记住。LEF 由 `read_lef` 命令进入 odb 数据库：解析器 `odb::lefin` 把工艺规则建成 dbTech 对象（层、过孔、规则全在里面），把每个 MACRO 建成 dbMaster 对象（尺寸、对称性、引脚 dbMTerm、阻挡区），之后布局器看 dbMaster 的尺寸摆单元，布线器看 dbTech 的规则拉线。Liberty 由 `read_liberty` 命令进入时序引擎：OpenSTA 的 `LibertyReader` 用专门的词法语法分析器解析文本，建成 LibertyLibrary、LibertyCell、TimingArcSet 这些对象，时序分析时每过一个门就调 GateTableModel 查一次表。ORFS 里这一切由平台的 config.mk 声明文件路径、由 `load.tcl` 等脚本按顺序执行读入，03 部分拆流程时会看到现场。

## 术语与源码对照

**LEF**（Library Exchange Format）是几何与规则文件，分**工艺 LEF**（tech LEF，层与制造规则）和**单元 LEF**（MACRO 定义）；**DBU**（database unit）是整数坐标单位，sky130hd 里 1 微米等于 1000 DBU；**SITE** 是单元摆放的格子系统；**PITCH** 是布线轨道间距；**OBS**（obstruction）是单元内的布线阻挡区，标准单元的电源轨就藏在那里；**Liberty**（.lib）是行为文件，记录逻辑函数、延迟与功耗；**工艺角**（corner）是工艺偏差、温度、电压的一种组合工况；**时序弧**（timing arc）是单元输入到输出的一条延迟路径；**查表延迟模型**（table lookup）用 slew 和负载电容两个维度插值出延迟。源码对照：sky130hd 的两类文件在 `workspace/repos/OpenROAD-flow-scripts/flow/platforms/sky130hd/` 的 `lef/` 和 `lib/` 目录，路径由同目录 `config.mk` 的 `TECH_LEF`、`SC_LEF`、`LIB_FILES` 变量声明；LEF 解析器在 `openroad/odb/src/lefin/`，`read_lef` 命令定义在 `openroad/OpenRoad.tcl`；Liberty 解析器在 `openroad/sta/liberty/LibertyReader.cc`，`read_liberty` 命令在 `openroad/sta/liberty/Liberty.tcl`，查表数据结构在 `openroad/sta/include/sta/TableModel.hh` 与 `TimingArc.hh`。
