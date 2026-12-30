# 用 OpenROAD GUI 看懂芯片版图

日志和报告都是文本，它们能告诉你"3_3 这步 overflow 收敛到 0"或者"拥塞热点在某个区域"，但说不清那个区域长什么样、跟旁边的大宏单元是什么关系、关键路径在版图上拐了怎样一个弯。物理设计的问题天然是几何问题，所以 OpenROAD 配了一个相当完整的图形界面。这一章讲怎么打开它、每个面板是干嘛的、以及一套用 GUI 排查问题的固定动作。

从 ORFS 进 GUI 是最顺的路。上一章说过每个阶段都有检查点 .odb，Makefile 为它们生成了成套的快捷目标：`make gui_floorplan` 加载 `2_floorplan.odb`，`make gui_place` 加载 `3_place.odb`，然后依次是 `gui_cts`、`gui_grt`、`gui_route`、`gui_final`，连 `gui_synth` 都有。任何 results 目录里的产物文件还有通用形式 `gui_<文件名>`，.odb、.def、.v 三种都认。某步失败时 run_step.tcl 写了失败检查点，对应的 `make gui_<步骤名>-failed` 直接打开失败现场。同一套目标还有两个变体：`open_<阶段>` 不开窗口、进纯命令行的 OpenROAD 交互会话，`web_<阶段>` 起浏览器版查看器。这些目标底层都走 `flow/scripts/open.tcl`：按 ODB_FILE、DEF_FILE、V_FILE 环境变量决定用 read_db 还是 read_lef 加 read_def 还是 link 网表，且 GUI_TIMING 默认为 1，会顺带把 Liberty 和寄生数据读进来，时序面板开箱即用。不经过 ORFS 的话，直接 `openroad -gui` 启动空界面再手动 read_db，或者在批处理会话里调 `gui::show` 命令把当前设计弹出来。还有个好玩的目标 `make view_cells`，把整个标准单元库摆出来看，第一次想直观感受"标准行长什么样"就用它。

界面布局记住一个中心加两翼。中心是版图画布，底层由后台渲染线程把数据库里的几何画到屏幕：实例形状和轮廓、行、布线、过孔、阻挡区、轨道、GCell 网格、IO 引脚，每类对象都能单独控制画不画。左边翼是 Display Control 面板，一棵勾选树按层和对象类型控制可见性与可选性，还能调颜色和填充样式；排查问题时最常用的操作就是只开相关的两三层，比如只看 met4 和 met5，其他全关。右边翼是一排功能面板：Inspector 看选中对象的属性，Hierarchy Browser 浏览逻辑层次，Timing Report 看时序路径，DRC Viewer 看规则违例标记，Clock Tree Viewer 看时钟树，Charts 看统计图表，Help 内置文档。底部是 Script 面板，一个完整的 Tcl 控制台，GUI 里能做的一切操作都有对应的 `gui::` 前缀命令可以在这里敲，这意味着整个界面是可脚本化的，后面会用到。

几个面板值得展开说。Inspector 是"选中即解剖"：点一个实例，它的单元名、master、位置、朝向、摆放状态、所有引脚连接全列出来，数据来自每类数据库对象的描述器接口，部分属性还能就地编辑，比如直接改实例的位置和朝向。看线网就点它的任意一段，引脚、驱动关系、布线几何都在。热图（Heat maps，在 Tools 菜单下）是全局体检工具，六种内置数据源：Pin Density 看引脚密度，Placement Density 看摆放密度，Power 看功耗密度，Routing 看全局布线拥塞，RUDY 是布线前的拥塞预估（按矩形均匀线密度算的），IR Drop 看电源压降。用法就是对着红区找问题：摆放密度长期顶着上限的区域，布线阶段大概率拥塞；Routing 热图的红块跟 congestion.rpt 里的数字是同一份数据的两种呈现；IR Drop 热图的热点直接指向电源网织得太稀的位置。这六种热图的数据源分散在不同模块里注册，拥塞和 RUDY 在 grt，IR Drop 在 psm，其余三种是内置的，这个架构第 05 部分拆 grt 时还会碰到。

Timing Report 面板是时序排查的主战场：分 setup 和 hold 两页列出路径表，点开一条看逐级的延迟明细，还能把这条路径的时序锥画到版图上，命令形式是 `gui::show_worst_path` 和 `display_timing_cone`。配合上一章讲的 report_checks 输出看，文本给你数字，面板给你几何直觉：路径为什么慢，看一眼线在版图上绕了多远就明白了。Clock Tree Viewer 把 CTS 之后的时钟树画成树状结构，插入延迟、skew 一目了然，`gui::select_clockviewer_clock` 切换时钟。DRC Viewer 加载详细布线的违例标记，逐个定位到版图坐标，跟 5_route_drc.rpt 对着看。追踪单根线网有专门手段：`gui::focus_net` 让画布只画指定网并标出走向，`gui::highlight_net` 高亮，右键菜单还能顺着连接关系扩选相连的实例和整棵缓冲树。量距离用标尺（`gui::add_ruler`），截图用 `gui::save_image`，甚至能用 gif 系列命令把一步步变化录成动图；ORFS 的 finish 阶段则有个 save_images.tcl 自动存图，用的是 save_image 输出 .webp 静态截图，不是动图。

顺带交代一下 GUI 的工程架构，因为后面读源码会遇到。它分两层：Qt 窗口层在 `openroad/gui/`，主窗口、各面板、渲染线程都是 Qt6 的类；设备无关的绘图核心在 `openroad/web/`，抽象出画笔、渲染器、对象描述器和一个分发中枢单例，各引擎模块往中枢注册自己的叠加渲染器和热图数据源。这个分层的直接收益是同一套核心既撑 Qt 界面也撑浏览器查看器，`openroad -web` 和 `web_<阶段>` 目标走的就是后者。GUI 的 Tcl 命令大部分由 SWIG 接口文件 `openroad/gui/src/gui.i` 直接生成，少数带复杂参数解析的在 `gui.tcl` 里再包一层。

最后给一套固定排查动作收束这章。时序违例：`make gui_place` 或对应阶段，Timing 面板找最差路径，画到版图上，看是绕远了还是挤在拥塞区，决定是改布局还是修约束。拥塞：`make gui_grt`，开 Routing 热图，对照 congestion.rpt 的红区，看是密度问题还是宏单元摆位问题。DRC 违例：`make gui_route`，DRC Viewer 逐条定位，看违例处的线间距和过孔。失败现场：`make gui_<步骤名>-failed`，失败检查点里就是报错瞬间的数据库状态。图形界面把"文本世界的数字"翻译回"几何世界的位置"，这个翻译能力就是它全部的价值。

## 术语与源码对照

**画布**（layout viewer）是中央版图绘制区；**图层控制**（display controls）管各类对象的可见可选；**检查器**（inspector）展示选中对象属性；**热图**（heat map）是六种密度/拥塞/压降的伪彩叠加；**时序锥**（timing cone）是影响某端点的全部上游逻辑；**标尺**（ruler）量版图距离；**失败检查点**（-failed.odb）是步骤报错瞬间的设计快照。源码对照：GUI 窗口层在 `workspace/repos/OpenROAD/openroad/gui/src/`，主窗口 `mainWindow.cpp`、画布 `layoutViewer.h`、渲染线程 `renderThread.cpp`、时序面板 `timingWidget.h`、时钟面板 `clockWidget.h`、DRC 面板 `drcWidget.h`；设备无关绘图核心在 `openroad/web/include/web/core.h`，热图框架在 `openroad/web/include/web/heatMap.h` 与 `openroad/web/src/heatMapCore.cpp`，拥塞热图源在 `openroad/grt/src/heatMap.cpp`，IR Drop 热图源在 `openroad/psm/src/pdnsim.cpp`；Tcl 命令定义在 `openroad/gui/src/gui.i` 与 `gui.tcl`；ORFS 侧的打开脚本是 `flow/scripts/open.tcl`，快捷目标定义在 `flow/Makefile`。
