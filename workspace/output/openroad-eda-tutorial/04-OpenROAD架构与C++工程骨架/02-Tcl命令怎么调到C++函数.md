# Tcl 命令怎么调到 C++ 函数

你在 openroad 提示符下敲 `detailed_placement`，回车，几十万个单元开始挪位置。这一章把这条命令从键盘到 C++ 算法的完整链路拆开，顺便把日志系统、Python 绑定这些配套设施一起讲清。这套机制是全仓库统一的，拆透一个命令等于拿到所有三十九个模块的钥匙。

链路一共三层。最上层是用户敲的 Tcl 命令，其实是模块自带 .tcl 脚本里定义的一个 proc，负责参数解析；中间层是 SWIG 自动生成的胶水，把 Tcl 世界的数据结构翻译成 C++ 函数调用；最底层是真正的引擎类。三层各有一个代表文件，拿 dpl 模块的三件套逐个看。

第一层，`openroad/dpl/src/Opendp.tcl`，真实开头长这样：

```tcl
sta::define_cmd_args "detailed_placement" { \
                           [-max_displacement disp|{disp_x disp_y}] \
                           [-disallow_one_site_gaps] \
                           [-incremental] \
                           [-report_file_name file_name] \
                           [-use_diamond_legalizer] \
                           ...}

proc detailed_placement { args } {
  sta::parse_key_args "detailed_placement" args \
    keys {-max_displacement -report_file_name \
          -site_search_window -row_search_window -drc_penalty} \
    flags {-disallow_one_site_gaps -incremental -use_diamond_legalizer ...}
  ...
}
```

注意 proc 的参数解析不是各模块自己手写的，而是复用 OpenSTA 带来的一套框架：`define_cmd_args` 先把命令的参数语法注册进一张全局表，`-help` 的用法说明就从这张表生成（实现在 `openroad/sta/tcl/Util.tcl`）；`parse_key_args` 把用户传入的参数拆成带值的 keys 和纯开关的 flags 两组；配套还有 `check_positive_integer` 这类校验 proc 和统一的 `sta::error DPL 31 "..."` 报错出口。这就是为什么 OpenROAD 所有命令的参数风格、help 输出、报错格式高度一致：它们共享同一套解析器。proc 解析完参数，最后一步是调中间层的 C++ 函数。

第二层，`openroad/dpl/src/Opendp.i`，SWIG 接口文件，核心是一个 `%inline` 块，里面的 C++ 函数会被 SWIG 原样编进胶水代码并暴露成 Tcl 命令。真实片段：

```cpp
detailed_placement_cmd(int max_displacment_x,
                       int max_displacment_y,
                       const char* report_file_name,
                       bool incremental,
                       ...){
  dpl::Opendp *opendp = ord::OpenRoad::openRoad()->getOpendp();
  opendp->detailedPlacement(max_displacment_x, max_displacment_y, ...);
}
```

（源码里参数名 displacment 少个 e，是上游真实的拼写，照录不误。）这几行信息量很大：SWIG 负责把 Tcl 的字符串和数字转成 C++ 类型，函数体自己不干任何算法，只做一件事，从全局单例 `ord::OpenRoad::openRoad()` 拿引擎对象的 getter，然后转发调用。全仓库所有模块的 `_cmd` 函数都是这个模式，读懂一个就读懂全部。构建时 bazel 的 `tcl_wrap_cc` 规则（`bazel/tcl_wrap_cc.bzl`）对 .i 文件跑 `swig -tcl8 -c++ -module dpl -namespace -prefix dpl`，生成一个含 `Dpl_Init` 入口函数的 C++ 文件，`-namespace -prefix` 让暴露出来的命令落在 dpl 命名空间下，避免几十个模块的命令名互相踩。

第三层是 `opendp->detailedPlacement(...)` 背后的算法实现，那是第 05 部分的事。这里补上把三层粘起来的最后一块：那些 .tcl 脚本是怎么进到可执行文件里的。答案在 `openroad/dpl/src/MakeOpendp.cpp`，去掉头文件包含后的核心段就这几行：

```cpp
extern "C" {
extern int Dpl_Init(Tcl_Interp* interp);
}

namespace dpl {
extern const char* dpl_tcl_inits[];

void initOpendp(Tcl_Interp* tcl_interp)
{
  // Define swig TCL commands.
  Dpl_Init(tcl_interp);
  // Eval encoded sta TCL sources.
  utl::evalTclInit(tcl_interp, dpl::dpl_tcl_inits);
}
}
```

`dpl_tcl_inits` 这个字符数组是构建期由 bazel 的 `tcl_encode` 规则生成的：它调 `etc/file_to_string.py` 把 Opendp.tcl 的内容编码塞进 C++ 数组，运行时 `utl::evalTclInit`（实现在 `openroad/utl/src/decode.cpp`）解码出来在解释器里 eval。所以 openroad 二进制是完全自包含的，不需要在运行环境里带着脚本目录。每个模块都有一个这样的 `init<模块>` 函数，先注册 SWIG 命令再 eval 自己的 Tcl。

启动时谁来调这些 init？看 `openroad/OpenRoad.cc` 里 `OpenRoad::init` 的顺序：先把全部引擎对象 new 出来（Logger、dbSta、IOPlacer、Opendp、GlobalRouter、Resizer、TritonCTS、Tapcell、MacroPlacer、TritonRoute、Replace、PDNSim、PdnGen 等三十多个），然后调 ord 自己的 SWIG 注册 `Ord_Init`、eval 嵌入的 `OpenRoad.tcl` 和 `Metrics.tcl`、初始化 Logger，接着按固定顺序调各模块的 init（gui、odb、upf、ifp、dbSta、syn、rsz、ppl、gpl、dpl、fin、grt、cts、tap、mpl、drt、psm、ant、pdn、stt、dft 等等），最后 eval 三句收尾：`sta::define_sta_cmds`、`namespace import sta::*`、`odb_install_unknown`。其中 `OpenRoad.tcl` 定义了 ord 层的门面命令，read_lef、read_def、write_db、read_db 这些你在 ORFS 脚本里天天见的命令就在这里，它们内部调 SWIG 暴露的 `ord::read_lef_cmd` 等函数，再落到 `ord::OpenRoad` 的成员方法上。而 `namespace import sta::*` 解释了为什么 create_clock、report_checks 这些 sta 命令不用带前缀就能敲。

所有 `_cmd` 函数都去拿的那个单例，值得正面介绍一下。`ord::OpenRoad`（`include/ord/OpenRoad.hh`）持有整个系统的全局状态：`db_` 是 odb 数据库指针，`sta_` 是时序引擎，然后是 resizer、opendp、replace、tritonCts、global_router、detailed_router、pdnsim、pdngen 等每个引擎一个指针，配套一整套 getter（getDb、getSta、getResizer、getOpendp 等）。跨模块取当前设计的标准姿势是一条链：`OpenRoad::openRoad()->getDb()->getChip()->getBlock()`。这个版本还新增了 `ord::Tech`、`ord::Design`、`ord::Timing` 三个封装对象：Tcl 路径继续走单例，Python 路径则每次 `Tech()` 新建一个独立的 OpenRoad 实例，`Design` 提供 readDb、writeDb、readVerilog、link 这些设计操作，`Timing` 提供查 slack、slew、时序路径的报表接口。

Python 这条通道顺带说清。每个模块还有一个 `*-py.i` 文件（比如 dpl 的 Opendp-py.i），bazel 的 `python_wrap_cc` 规则生成 Python 扩展，但所有模块的扩展最终链进同一个 `_openroad.so`（根 BUILD.bazel 的 linkshared 目标），再由 `python/modules/_openroad_loader.py` 装一个 importlib 的 MetaPathFinder，把 `openroad.odb`、`openroad.dpl` 这组导入名全部映射到这份 so 上，多个 Python 模块共享同一份 C++ 全局状态。Python 侧找当前 OpenRoad 实例用 `ord::getOpenRoad()`，找不到会报 ORD-105。数据库的 Python 形态是 `openroad.odb`，主 SWIG 文件在 `openroad/odb/src/swig/common/odb.i`。

最后是日志与错误码，它是读源码和排错的坐标系。核心类 `utl::Logger`（`openroad/utl/include/utl/Logger.h`，底层用 spdlog），C++ 侧五个级别的方法：`report` 正常输出，`info(tool, id, fmt, ...)`，`warn(...)`，`error(...)` 抛异常终止当前命令，`critical(...)` 直接退出进程。tool 参数是 FOREACH_TOOL 宏定义的枚举，ORD、ODB、IFP、DPL、GPL、RSZ、CTS、GRT、DRT、RCX、STA 这些三字母前缀全在名单里；id 是四位以内的数字，输出格式拼成 `[WARNING DPL-0003] 消息正文`。这个错误码体系是双向导航：日志里的编号补足四位（error 调用里写 116，日志就显示 GRT-0116），看到 `[ERROR RSZ-2007]`，去源码里按调用形式 grep `RSZ, 2007` 就能找到打印它的那一行；反过来读代码时看到某个 error 调用，就知道线上报什么样子。Tcl 侧有对应的 `utl::report/info/warn/error` 命令，SWIG 生成，前面看到的 `sta::error DPL 31` 报错最终也是这套格式。配套设施还有：`debugPrint` 宏加 `set_debug_level` 命令控制分模块分级别的调试输出，`suppress_message` 按错误码静音，`utl::metric` 系列把指标写进 JSON（ORFS 每步的 .json 指标文件就是它们产的）。

## 术语与源码对照

**SWIG** 是把 C++ 函数自动生成 Tcl/Python 绑定的接口编译器，接口文件扩展名 .i，`%inline` 块里的函数直接变成脚本命令；**胶水层**指每模块的 :ui 构建目标（SWIG 生成代码加嵌入式 Tcl）；**单例中枢**是 `ord::OpenRoad`；**错误码**格式为 工具前缀-四位数字，定义与打印共用一套。源码对照：三件套样例在 `workspace/repos/OpenROAD/openroad/dpl/src/` 的 `Opendp.tcl`、`Opendp.i`、`MakeOpendp.cpp`；参数解析框架在 `openroad/sta/tcl/Util.tcl`；构建规则在 `bazel/tcl_wrap_cc.bzl`、`bazel/python_wrap_cc.bzl`、`bazel/tcl_encode_or.bzl`；启动与注册在 `openroad/Main.cc` 和 `openroad/OpenRoad.cc`；ord 层门面命令在 `openroad/OpenRoad.tcl`；Logger 在 `openroad/utl/include/utl/Logger.h` 与 `openroad/utl/src/Logger.cpp`；Python 加载器在 `python/modules/_openroad_loader.py`。下一章进整套系统的地基：OpenDB 内存模型。
