# 网表与约束文件：Verilog 与 SDC

流程里从头到尾都有两种文本在流转：网表和约束。网表是合成阶段 Yosys 吐出来的 `1_2_yosys.v`，也是收尾阶段写出的 `6_final.v`；约束是设计目录里那份 `constraint.sdc`。日志里的经典报错，一半跟它们有关："cell某某找不到"是网表里的单元名在库里对不上号，"unconstrained endpoint"是 SDC 忘了约束某个端口。这一章把两种文件掰开讲清楚。

Verilog 这个语言在这条流程里其实以两种面貌出现，先分清楚。第一种是 RTL，人写的行为级描述，可以有 always 块、加减法、if else 这些"描述意图"的语法，综合工具的工作就是把它们翻译成具体门电路。第二种是门级网表，纯结构级描述，全文只剩下三样东西：端口声明、wire 声明、单元实例化，再没有一行行为代码。语法上两者是同一种语言，区别在于实例化的对象：网表里被实例化的只能是工艺库里的标准单元。OpenROAD 仓库的测试数据里有个麻雀虽小五脏俱全的真实网表，`openroad/cut/test/side_outputs_extract_logic_depth.v`，Yosys 生成的，核心部分全文如下：

```verilog
module top(clk, a, b, c, d);
  input clk;
  input a;
  input b;
  output c;
  output d;

  wire flop_net;
  wire and_output;
  wire _unconnected_1;
  wire _unconnected_2;

  AND2_X1 _403_ (
    .A1(a),
    .A2(b),
    .ZN(and_output)
  );

  INV_X1 _400_ (
    .A(and_output),
    .ZN(flop_net)
  );

  DFF_X1 output_flop (
    .CK(clk),
    .D(flop_net),
    .Q(c),
    .QN(_unconnected_1)
  );

  DFF_X1 output_flop2 (
    .CK(clk),
    .D(and_output),
    .Q(d),
    .QN(_unconnected_2)
  );
endmodule
```

逐行读一遍。`AND2_X1` 是单元名，来自平台的 Liberty 库，就是上一章讲的那种带驱动强度档位的标准单元；`_403_` 是实例名，综合工具自动编号生成的；括号里的 `.A1(a)` 是引脚映射，把实例的 A1 脚接到名为 a 的线上。这个电路的功能一目了然：a 和 b 做与，结果一路经反相器进触发器输出 c，另一路直接进第二个触发器输出 d，两个 DFF 的 QN 互补输出没人用，挂到 `_unconnected_` 线上。用程序员的话说，网表就是一张对象清单：每个实例是一个对象，每根 wire 是一条连接关系，整个 module 是一张图，实例是节点、线网是边。后面所有引擎处理的设计，本质上都是这张图。作为对照，ORFS 默认设计 gcd 的 RTL 在 `flow/designs/src/gcd/gcd.v`，模块声明里是 32 位的 req_msg 输入、16 位的 resp_msg 输出，里面还有层次化的子模块实例，综合之后这些行为描述就消失了，只剩下库单元和线。

网表怎么进 OpenROAD 的内存，值得多说两句，因为"link"这个词在日志里出现频率很高。流程是两条命令：`read_verilog` 先把文本解析进一个临时的内存网络，这一步只是语法层面的读入，由 OpenSTA 的 `VerilogReader` 完成；然后 `link_design` 做链接：把网表里每个实例的单元名，拿去和已读入的 Liberty 库、LEF 库对号，对上号才能把临时网络变成 odb 数据库里真正的 dbInst、dbNet、dbITerm 对象。链接的实现在 `openroad/dbSta/src/dbReadVerilog.cc` 的 `Verilog2db` 类和 `dbLinkDesign` 函数，命令定义在同目录 `dbReadVerilog.tcl`。所以那个经典报错"cell not found"的准确含义是：网表里有个实例的单元名，Liberty 库里没有对应的 cell，链接断了，八成是网表和库不配套，比如拿 A 平台综合的网表去配 B 平台的库。反方向也通：`write_verilog` 把 odb 里的设计再写回网表文本，收尾阶段的 `6_final.v` 就是这么来的。ORFS 里这套动作封装在 `flow/scripts/load.tcl` 的 `load_design` 里：遇到 `.v` 输入就依次 `read_lef`、`read_verilog`、`link_design`。

再说 SDC。全称 Synopsys Design Constraints，虽然名字带着一家公司的商标，但它早就是行业通用的约束格式，本质是一堆 Tcl 命令，写在一个 `.tcl` 语法的文本文件里。它回答的问题是：时序分析拿什么当标准？没有 SDC，工具只知道电路的连接和延迟，根本不知道你要它跑多快，所有时序检查都无从谈起，日志里就会满屏 unconstrained。SDC 的全部命令定义在 OpenSTA 的 `openroad/sta/sdc/Sdc.tcl` 里，五千多行的 Tcl 文件，C++ 侧由 `openroad/sta/sdc/Sdc.cc` 的 Sdc 类管理约束对象。

直接读一份真实的。ORFS 里 `flow/designs/sky130hs/riscv32i/constraint.sdc` 的核心内容：

```tcl
set clk_period 4.0
set clk_io_pct 0.2

create_clock -name clk -period $clk_period [get_ports clk]
create_clock -name vclk_clk -period $clk_period
set_clock_latency 0.465 [get_clocks clk]
set_clock_latency 0.465 [get_clocks vclk_clk]

set_input_delay [expr { $clk_period * $clk_io_pct }] -clock vclk_clk $non_clock_inputs
set_output_delay [expr { $clk_period * $clk_io_pct }] -clock vclk_clk [all_outputs]
```

（原文件先 set 了一批变量再把非时钟输入收集进列表，这里把变量直接代入、循环略去，命令本身与原文等价。）对照第 01 部分的时钟章逐条看：`create_clock -period 4.0` 声明主时钟周期 4 纳秒，也就是要求芯片跑 250 MHz，这是整份约束的锚点。第二个 `create_clock` 没有指定任何端口，创建的是虚拟时钟（virtual clock）：它不对应芯片里的真实时钟树，专门给输入输出约束当参照系用，这是约束 IO 时序的标准手法。`set_clock_latency 0.465` 给时钟加上 0.465 纳秒的到达延迟预算，对应时钟从片外源头走到片内触发器的开销。`set_input_delay 0.8`（4.0 乘 0.2）的意思是：数据在时钟边沿之后 0.8 纳秒才能到达输入端口，因为上游电路自己也要花时间，这 0.8 纳秒要从芯片内部的 setup 窗口里扣掉；`set_output_delay` 同理，要求输出数据在边沿前 0.8 纳秒就稳定，给下游电路留出采样时间。你看，SDC 干的事就是把第 01 部分讲的那些物理约束，写成工具能机读的合同条款。

SDC 命令可以按用途分四类，都是 `Sdc.tcl` 里真实存在的：时钟类有 `create_clock`、`create_generated_clock`（从主时钟分频派生的时钟）、`set_clock_latency`、`set_clock_uncertainty`（给 skew 和抖动留的余量）、`set_clock_groups`（声明异步时钟组，互相不检查时序）；IO 类有 `set_input_delay`、`set_output_delay`、`set_load`（端口外挂负载电容）、`set_drive` 和 `set_driving_cell`（输入端口的驱动能力）；例外类有 `set_false_path`（声明某条路径不需要时序检查，比如跨异步时钟域）、`set_multicycle_path`（声明某条路径允许用多个周期完成）、`set_max_delay`、`set_case_analysis`（把某根线钉死在固定值上做分析）；设计规则类有 `set_max_capacitance`、`set_max_fanout`、`set_max_transition`，限制电容、扇出和信号转换时间，超了就算违例，rsz 修的就是这些。ORFS 每个设计目录里都有一份 `constraint.sdc`，由 `SDC_FILE` 变量指定，`load.tcl` 在链接完设计后 `read_sdc` 读入，各阶段写 `.odb` 检查点时还会配套写一份 `.sdc` 快照，保证任何一步都能独立恢复完整的分析环境。

## 术语与源码对照

**网表**（netlist）是纯结构级的电路连接清单，实例是节点、线网是边；**RTL** 是人写的行为级描述，综合后才变成网表；**实例化**（instantiation）加**引脚映射**（.pin(net) 语法）是网表的主体内容；**链接**（link）是把网表单元名对到库里的过程；**SDC**（Synopsys Design Constraints）是 Tcl 语法的时序约束文件；**虚拟时钟**（virtual clock）是不绑定端口、专用于 IO 约束的时钟；**输入输出延迟**（input/output delay）是芯片边界外的时间预算；**伪路径**（false path）与**多周期路径**（multicycle path）是最常用的两类时序例外。源码对照：Verilog 解析器在 `openroad/sta/verilog/VerilogReader.cc`；`read_verilog`、`link_design`、`write_verilog` 命令定义在 `openroad/dbSta/src/dbReadVerilog.tcl`，链接实现在同目录 `dbReadVerilog.cc`；SDC 命令定义在 `openroad/sta/sdc/Sdc.tcl`，C++ 实现在 `openroad/sta/sdc/Sdc.cc`；真实样例文件是 ORFS 的 `flow/designs/sky130hs/riscv32i/constraint.sdc` 与 `openroad/cut/test/side_outputs_extract_logic_depth.v`；ORFS 侧的读入封装在 `flow/scripts/load.tcl`。
