# 基于 OpenDB 编写自己的分析小工具

总有一些问题是你自己的：这个设计里哪种单元用得最多？哪根网扇出最大，要不要提前担心？哪些实例的位置状态不对劲？现有命令没有现成答案，但答案全在数据库里躺着。这一章动手写工具，两条路线：快的用 Python 脚本，十几行出结果；正式的照官方样例 exa 模块的骨架写一个 C++ 模块，能注册自己的 Tcl 命令。两条路线用的都是第 04 部分拆过的那套对象模型，正好检验学习成果。

Python 路线的入口在第 04 部分讲过：所有 SWIG 绑定链在同一个 `_openroad.so` 里，`openroad` 包懒加载出 Tech、Design 这些顶层对象，odb 数据库类从 `odb` 模块导入。官方测试 `python/openroad/openroad_test.py` 里的用法就是权威示范，照它写一个真实小工具，统计单元使用分布、找出扇出最大的十根网：

```python
from collections import Counter

import odb
from openroad import Design, Tech

tech = Tech()                 # 新建一个独立的 OpenROAD 实例
design = Design(tech)
design.readDb("6_final.odb")  # .odb 检查点自带全部数据，不用再读 LEF

block = design.getBlock()

usage = Counter()
for inst in block.getInsts():
    usage[inst.getMaster().getName()] += 1

print("== 单元使用量前 10 ==")
for name, count in usage.most_common(10):
    print(f"{count:8d}  {name}")

fanout = []
for net in block.getNets():
    fanout.append((net.getName(), net.getITerms().size()))
fanout.sort(key=lambda item: -item[1])

print("== 扇出最大的 10 根网 ==")
for name, count in fanout[:10]:
    print(f"{count:8d}  {name}")
```

每一行都是前面章节核实过的 API：Tech 的构造在幕后 new 了一个 ord::OpenRoad 并初始化解释器；readDb 走 dbDatabase::read 反序列化，ORFS 各阶段的 .odb 检查点直接就能喂；getInsts 和 getNets 返回 dbSet 视图，range-for 遍历；getMaster().getName() 拿单元名；getITerms().size() 数实例引脚算扇出。两个坑提前说：Tech 对象必须活着，官方测试专门验证过，把它 del 掉再调 openroad.get_db() 会报 ORD-0105，因为全局实例跟着析构了；还有 Python 侧每个 Tech() 都是独立实例，不共享状态，想在一个进程里对比多个设计就建多个 Tech，官方测试也演示了这一点。需要在脚本里借用现成 Tcl 命令时，design.evalTclString("report_design_area") 是官方留的口子。Tcl 路线本身更适合做胶水：交互模式里组合现成命令，或者用 sta 的集合查询命令（get_ports 这类）查时序侧的问题，物理遍历类的活交给 Python 或 C++。

C++ 路线照抄 exa。这个模块在源码地图章里介绍过，是官方明说"演示怎么往 OpenROAD 加新工具"的样例，它的文件清单就是你新模块的模板：`openroad/exa/` 下有 include/exa/example.h 和 MakeExample.h 两个公共头，src/ 下 example.cpp 是实现、example.i 是 Tcl 的 SWIG 接口、example-py.i 是 Python 绑定、example.tcl 是命令定义、MakeExample.cpp 是模块初始化，外加 BUILD 和 test/ 目录（basic.tcl 测试加 BUILD 注册）。假设要做个 mytool 模块，完整接线六步，每步都对准仓库里的真实机制：第一步建目录和类，MyTool 类的构造函数照 tap 模块的样子收 `odb::dbDatabase*` 和 `utl::Logger*` 两个参数，用时 `db_->getChip()->getBlock()` 拿块；第二步写 SWIG 接口，mytool.i 的 %inline 块里定义 `mytool::report_fanout_cmd(...)` 这样的函数，内部 `ord::OpenRoad::openRoad()` 拿单例再取自己的引擎对象；第三步写 mytool.tcl，用 sta::define_cmd_args 注册参数语法、sta::parse_key_args 解析，转调 _cmd 函数；第四步写 MakeMyTool.cpp，照 dpl 的 MakeOpendp.cpp 结构：extern "C" 声明 SWIG 生成的 Mytool_Init，initMyTool 里先调它再 utl::evalTclInit 执行嵌入的 Tcl；第五步接线到中枢，include/ord/OpenRoad.hh 加成员指针和 getMyTool()，openroad/OpenRoad.cc 的 init 里 new MyTool 并按序调 initMyTool，根 BUILD.bazel 的 OPENROAD_LIBRARY_DEPS 清单加 `//openroad/mytool` 和 `//openroad/mytool:ui` 两条；第六步照 exa/test 写 basic.tcl 测试并在 test/BUILD 注册。模块自己的 BUILD 文件照 dpl 的结构写：一个 cc_library 装实现，tcl_wrap_cc 规则跑 SWIG（module 和 namespace_prefix 都填 mytool），tcl_encode 规则把 mytool.tcl 编成字符数组。算法核心的样子：

```cpp
#include "odb/db.h"
#include "utl/Logger.h"

void MyTool::reportFanout(int top_n) {
  odb::dbBlock* block = db_->getChip()->getBlock();
  std::vector<std::pair<std::string, int>> fanout;
  for (odb::dbNet* net : block->getNets()) {
    fanout.emplace_back(net->getName(), net->getITerms().size());
  }
  std::sort(fanout.begin(), fanout.end(),
            [](const auto& a, const auto& b) { return a.second > b.second; });
  for (int i = 0; i < std::min(top_n, (int) fanout.size()); i++) {
    logger_->report("fanout {}: {} ({})", i, fanout[i].first, fanout[i].second);
  }
}
```

有个日志细节要注意：logger 的 info、warn、error 都要带工具前缀和四位数字 ID，前缀名单写死在 `openroad/utl/include/utl/Logger.h` 的 FOREACH_TOOL 宏里（DPL、GPL、EXA 那一串）。给上游正式贡献新模块时要在宏里添自己的前缀；本地实验阶段可以先借用 UTL 或 ORD 前缀，或者像上面例子那样用不需要前缀的 report 方法输出。错误码别跟现有的撞车，etc/find_messages.py 会查重。

两条路线怎么选，一句话：一次性的分析问题用 Python，改都不用改仓库，拿着 .odb 就能跑；要反复用、要快、要给团队用、想给上游提 PR 的，做成 C++ 模块走完整接线。中间态也存在，Python 工具验证过的逻辑移植进 C++ 模块，很多上游功能就是这么长出来的。写完之后别忘了把自己的工具跑在真实产物上：ORFS 跑一遍 gcd，results 目录里从 1_synth.odb 到 6_final.odb 一排检查点，每个阶段的数据库都是你的测试集，看着自己工具输出的扇出榜单在阶段之间怎么变化，本身就是对全流程理解的一次检验。

## 术语与源码对照

**Python 绑定**入口是 `openroad` 包与 `odb` 模块，共享同一份 C++ 状态；**Tech/Design** 是 Python 侧的技术与设计顶层对象；**evalTclString** 是 Python 里借用 Tcl 命令的口子；**exa 模块**是官方的新工具样例；**OPENROAD_LIBRARY_DEPS** 是根 BUILD.bazel 里的模块接线清单；**FOREACH_TOOL** 是日志工具前缀的注册宏。源码对照：Python 包在 `workspace/repos/OpenROAD/python/openroad/`（用法示范 `openroad_test.py`），Tech/Design 声明在 `include/ord/Tech.h` 与 `include/ord/Design.h`；exa 样例在 `openroad/exa/` 全目录；接线点三处：`include/ord/OpenRoad.hh`、`openroad/OpenRoad.cc` 的 init、根 `BUILD.bazel`；SWIG 与嵌入 Tcl 的构建规则在 `bazel/tcl_wrap_cc.bzl` 与 `bazel/tcl_encode_or.bzl`；日志前缀在 `openroad/utl/include/utl/Logger.h`，错误码查重在 `etc/find_messages.py`。下一章收尾：流程报错了怎么系统地排查。
