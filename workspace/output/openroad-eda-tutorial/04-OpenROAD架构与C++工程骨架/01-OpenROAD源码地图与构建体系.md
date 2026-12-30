# OpenROAD 源码地图与构建体系

从这一章开始进 OpenROAD 引擎仓。第一个拦路虎很实际：`openroad/` 目录下躺着三十九个模块，名字全是缩写，git 历史里的旧文章还动辄引用一个根本不存在的 `src/` 路径。这一章给你一张按真实仓库核实的地图：目录怎么组织、模块怎么分组、构建体系怎么运转、测试放在哪。地图在手，后面每章进具体模块都不会迷路。

先说一个会直接绊到新人的大事实：这个版本的 OpenROAD 已经没有 CMake 构建了。根目录的 `CMakeLists.txt` 还在，但内容只剩一条 FATAL_ERROR 报错提示，告诉你从 2026 年 11 月起仓库改为 Bazel-only。真实的构建命令是 `bazelisk build //:openroad`，产物在 `bazel-bin/openroad/openroad`；跑测试用 `bazelisk test //openroad/<模块>/test/...`。网上大量教程和博客还在教 cmake 加 make 的老路子，照着跑必然失败，以仓库根的 CLAUDE.md 和 BUILD.bazel 为准。依赖管理也整个搬到了 Bazel 体系：`MODULE.bazel` 是依赖清单，abc、boost 的一堆分库、eigen、fmt、spdlog、swig、tcl_lang、qt-bazel、or-tools 这些重型依赖全从 Bazel Central Registry 拉取，仓库里 `third-party/` 只留了五个 vendored 小库（core-math、gif-h、linenoise、lodepng、stb_truetype）。`bazel/` 目录放着项目自己的构建规则，其中三条最重要，后面讲 Tcl 胶水时是主角：`tcl_wrap_cc` 调 SWIG 生成 Tcl 扩展的 C++ 代码，`python_wrap_cc` 生成 Python 扩展，`tcl_encode` 把 .tcl 脚本编码进 C++ 字符数组。

仓库顶层的分工：`openroad/` 放全部模块，每个模块一个子目录，里面通常有 src、include、test 和自己的 BUILD 文件；`include/ord/` 是核心公共头，只有五个文件（OpenRoad.hh、Design.h、Tech.h、Timing.h、InitOpenRoad.hh），是跨模块接口的门面；`python/` 是 Python 包封装；根 `test/` 放全流程回归测试和测试用的平台数据；`docs/` 是文档。模块内部的路数高度一致，以 dpl 为例：`src/` 放实现，`include/dpl/` 放公共头，`test/` 放测试，`BUILD` 定义两个库目标，一个纯算法实现库、一个带 SWIG 胶水的 `:ui` 库。根 `BUILD.bazel` 里一个叫 OPENROAD_LIBRARY_DEPS 的清单把每个模块的这两类库逐条列出来，链进最终可执行文件，这份清单本身就是"哪些模块进了主程序"的权威名单。

模块清单按流水线角色分组记，比字母序好使得多。下表每个模块一句话，全部来自各模块 README 或构建文件的真实描述：

| 分组 | 模块 | 一句话职责 |
|---|---|---|
| 数据与基础设施 | odb | OpenDB 设计数据库，LEF/DEF/GDS 读写，一切数据的家 |
| | sta | OpenSTA 静态时序引擎，git 子模块，指向 OpenSTA 仓库 |
| | dbSta | OpenSTA 与 odb 的适配层，dbNetwork、read_verilog/link_design |
| | utl | Logger、指标、man、tee 等公共设施 |
| | stt | 直角 Steiner 树构造，供 grt 使用 |
| | est | 轻量寄生参数估计，estimate_parasitics 命令的东家 |
| | tst | gtest 单测基础设施，不链进主程序 |
| 布图与电源 | ifp | 初始化布图规划，die/core 区域、行、轨道 |
| | mpl | 层次化宏单元摆放（Hier-RTLMP） |
| | pdn | 电源分配网络生成器（PDNGEN 血统） |
| | tap | tapcell 与 endcap 插入 |
| | ppl | IO 引脚摆放（Pin Placer） |
| | pad | 芯片级 IO 环与 bump 连接（ICeWall 血统） |
| | cgt | 时钟门控自动插入，用 ABC 验证正确性 |
| 布局 | gpl | 全局布局（RePlAce 血统），解析式静电力学算法 |
| | dpl | 详细布局与合法化（Opendp） |
| | rmp | 逻辑重组，接 ABC 做局部再综合 |
| 时序优化 | rsz | Gate Resizer，repair_design/repair_timing 全家桶 |
| | cut | 逻辑切割，从时序引擎抽逻辑锥给 ABC 处理 |
| 时钟 | cts | 时钟树综合（TritonCTS 2.0） |
| 布线 | grt | 全局布线（FastRoute 血统，另有 CUGR 引擎可选） |
| | drt | 详细布线（TritonRoute），pin_access 也在这 |
| | drc | FlexGC 设计规则检查引擎，仅供 drt 内部使用 |
| | ant | 天线规则检查，check_antennas |
| 提取与签核 | rcx | 寄生参数提取（OpenRCX），write_spef |
| | pex | 2.5D RC 提取器，配 fsv 的电容表 |
| | fsv | 场求解器，浮动随机游走算电容 |
| | fin | 金属密度填充，density_fill |
| | psm | IR drop 分析（PDNSim 血统） |
| | par | 约束驱动的设计划分（TritonPart 血统） |
| | dft | 可测试性设计，扫描链插入 |
| | upf | UPF 低功耗意图文件的读取与修改 |
| | wmk | 版图水印 |
| 综合 | syn | 集成综合，能 elaborate SystemVerilog 并映射工艺 |
| 平台与接口 | gui | Qt6 图形界面 |
| | web | 浏览器查看器，也是 GUI 的设备无关绘图核心 |
| | dst | 分布式计算的 worker 与负载均衡 |
| | ram | 实验性 RAM 生成器 |
| | exa | 示例模块，官方演示怎么往 OpenROAD 里加新工具 |

这张表还揭示了一个对读代码很重要的事实：模块之间不靠互相 include 头文件纠缠，而是都指向同一个中枢。`include/ord/OpenRoad.hh` 里的 `ord::OpenRoad` 单例持有全部引擎对象指针和数据库指针，每个模块的 init 函数在启动时被按序调用、把自己的 Tcl 命令注册进解释器，运行时再从单例拿别人的接口，比如 rsz 的构造函数同时收下 dbDatabase、dbSta、EstimateParasitics 和 dpl 的指针。新式代码里还多了一层解耦：跨模块依赖优先走 utl 的 ServiceRegistry 查接口，而不是直接依赖别的模块实现库。启动链路是 `openroad/Main.cc` 的 main 解析参数后调 Tcl_Main，`ord::tclAppInit` 先创建新引入的 `ord::Tech` 和 `ord::Design` 对象（这对 Python API 尤为重要，Tcl 侧则走单例），再 `ord::initOpenRoad` 完成上面说的全部注册。这条链下一章逐环拆。

测试体系两条线。单模块测试在各自的 `test/` 目录，主流形态是 Tcl 黄金文件式：一个 .tcl 驱动脚本读测试数据、跑命令、写出结果，跟仓库里存好的 .ok 或 defok 基准逐字节 diff，dpl 的 aes.tcl 就是典型；也有 Python 版（aes.py）和 gtest 的 C++ 单测（utl/test/cpp/ 里的 TestMetrics.cpp 这类）。根 `test/` 放的是跨模块全流程回归，比如 aes_nangate45.tcl 从读库一路跑到布线，配套 .metrics 和 .metrics_limits 文件做指标阈值检查，回归驱动是 test/regression。跑法统一走 Bazel：`bazelisk test //openroad/dpl/test/...` 测一个模块，`--test_output=errors` 看失败详情；代码风格有全仓 lint 目标 `bazelisk test //:lint_test`，自动修复用 `bazelisk run //:fix_lint`。

给读源码的实操路线收尾：进任何模块，先读它的 README.md（命令文档都在里面），再看 BUILD 文件确认目标结构，然后从 .tcl 命令定义文件顺藤摸到 SWIG 的 .i 文件和 C++ 实现；查一条日志的出处，直接拿 `[DPL-0003]` 里的编号去 grep。exa 模块是官方留的教学样例，想给 OpenROAD 加自己的工具，抄它的结构最快，第 06 部分动手环节我们就这么干。

## 术语与源码对照

**Bazel-only** 指本版本唯一构建体系，入口 `MODULE.bazel` 与根 `BUILD.bazel`；**模块胶水库**（:ui 目标）是每模块的 SWIG 加 Tcl 包装层；**单例中枢**指 `ord::OpenRoad`；**ServiceRegistry** 是 utl 里的跨模块接口查询机制；**黄金文件测试**（golden file test）是结果与基准文件 diff 的测试形态。源码对照：核心头文件在 `workspace/repos/OpenROAD/include/ord/`，程序入口 `openroad/Main.cc`，中枢实现 `openroad/OpenRoad.cc`，构建规则在 `bazel/` 目录，模块清单的权威来源是根 `BUILD.bazel` 的 OPENROAD_LIBRARY_DEPS，各模块职责描述在其自身 `openroad/<模块>/README.md`。
