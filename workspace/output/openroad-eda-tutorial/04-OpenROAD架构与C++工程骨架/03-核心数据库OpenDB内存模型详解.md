# 核心数据库 OpenDB 内存模型详解

设想没有 OpenDB 的世界：gpl 摆完位置把 DEF 写到磁盘，dpl 读进来合法化再写出去，rsz 又读进来插缓冲器。每步都是全量文本解析加全量重写，几百万对象的解析慢得没法忍；更要命的是没法做交互式修改，你在 GUI 里拖一个单元，总不能说"请把整个设计重新解析一遍"。OpenROAD 的解法是把整个设计常驻内存，建成一套 C++ 对象图，所有引擎直接操作这份共享数据，文本格式只在进出口出现。这套对象模型就是 OpenDB，代码在 `openroad/odb`，它的前身是商业公司 Athena Design Systems 的数据库，开源后经 Nefelus 之手进了 OpenROAD。这一章把对象层级、三大使用机制、序列化方式讲透，它是第 05 部分所有引擎章节的地基，也是第 06 部分你自己写工具时天天打交道的 API。

先看目录结构。公开头文件在 `openroad/odb/include/odb/`，聚合头 `db.h` 足有 292KB，所有公开类都在里面，但它是由代码生成器从 `src/db/` 下三百七十多个 `dbXxx.h/.cpp` 文件拼出来的，真实声明源在一个类一对文件里。读写器各占一个目录：`src/lefin/` 和 `src/lefout/` 管 LEF 进出，`src/defin/` 和 `src/defout/` 管 DEF 进出，`src/gdsin/` 和 `src/gdsout/` 管 GDS；`src/lef/` 和 `src/def/` 是第三方的参考解析器库，lefin/defin 底层调它们；`src/swig/` 是 Tcl 和 Python 绑定。

对象层级用 C++ 程序员的方式说最省事：dbMaster 是类定义，dbInst 是对象实例。LEF 里的一个 MACRO 读进来成为一个 dbMaster，网表里的一个实例成为一个 dbInst，每个 dbInst 通过 getMaster() 指回自己的模板。完整层级是这样：

```text
dbDatabase（根对象）
├── dbTech    工艺：层、过孔、规则（本版本挂在 dbChip 下）
├── dbLib     单元库：dbMaster、dbSite
│     └── dbMaster 单元模板
│           └── dbMTerm 模板端口 → dbMPin 端口几何
├── dbChip    芯片
│     └── dbBlock 顶层块（设计容器，最核心对象）
│           ├── dbInst  实例（getMaster/getOrigin/getOrient/getITerms）
│           │     └── dbITerm 实例引脚（连着 dbMTerm 和 dbNet）
│           ├── dbNet   线网（getWire/getSWires/getBTerms/getITerms）
│           ├── dbBTerm 块级端口（芯片对外的引脚）
│           ├── dbRow / dbTrackGrid 摆放行与布线轨道
│           ├── dbObstruction / dbBlockage 布线阻挡与摆放阻挡
│           ├── dbRegion / dbGroup / dbModule 分区、分组、逻辑层次
│           ├── dbVia / dbFill 过孔实例与填充图形
│           └── dbCapNode / dbRSeg 寄生 RC 节点与电阻段
└── dbGDSLib  GDS 图形数据容器
```

有一处版本差异要先说：这个快照的 OpenDB 已经支持 multi-tech、multi-chip，dbDatabase 的访问器是复数形式的 `getTechs()`、`getChips()`、`getLibs()`，dbTech 从 dbBlock 挪到了 dbChip 下面（dbBlock 的 getTech() 内部走 getChip()->getTech()），旧的单数 `getTech()` 标了 DEPRECATED、只在恰好一个 tech 时可用。单芯片场景下你按老直觉写代码没问题，但读源码看到复数接口不要奇怪。

dbBlock 是日常打交道最多的容器，它的 getter 清单几乎就是"一个设计里有什么"的答案：`getInsts()` 全部实例、`getNets()` 全部线网、`getBTerms()` 全部对外端口、`getRows()` 摆放行、`getTrackGrids()` 轨道、`getObstructions()` 布线阻挡、`getBlockages()` 摆放阻挡（注意 obstruction 管布线、blockage 管摆放，是两个类）、`getRegions()` 和 `getGroups()` 分区约束、`getDieArea()` 和 `getCoreArea()` 边界（都支持多边形，非矩形 floorplan 也能表达）、`getGCellGrid()` 全局布线网格、`getCapNodes()` 和 `getRSegs()` 寄生参数（rcx 提取的结果就挂在这）。dbNet 上区分两种线：普通信号线走 `getWire()` 返回的 dbWire，电源这类特殊线走 `getSWires()` 返回的 dbSWire，两者数据结构不同，pdn 生成的供电条全是 dbSWire 加 dbSBox 矩形。层次方面有两套并行的机制：物理层次是 dbBlock 嵌套，dbInst 用 `bindBlock()` 绑一个子 block，靠内部代理对象 _dbHier 连接；逻辑层次是 dbModule、dbModInst、dbModNet 这组对象，保留网表里的 module 结构，布图规划做宏聚类时要用它。

使用机制第一条：dbSet 迭代。容器的 getter 返回的都是 `dbSet<T>`，支持 range-for，遍历顺序保证按对象 ID 升序，还提供 size()、empty()、reverse()、hasMoreThan(n) 这些操作。真实用法看 tapcell 的源码（`openroad/tap/src/tapcell.cpp`）：

```cpp
for (auto* inst : db_->getChip()->getBlock()->getInsts()) {
  ...
}
for (auto* row : block->getRows()) {
  ...
}
```

跟遍历 std::vector 的手感几乎一样，差别是 dbSet 是数据库表的视图，不额外拷贝对象。

第二条：DBU 整数坐标。第 02 部分讲过 1 微米等于 1000 DBU，落到 API 上是三组函数：数据库级 `dbDatabase::getDbuPerMicron()`，块级 `dbBlock::getDefUnits()`（DEF 文件声明的单位）和 `dbBlock::getDbUnitsPerMicron()`，换算函数 `dbBlock::dbuToMicrons()` 与 `micronsToDbu()`。所有坐标 API 收发的都是 int 型 DBU，写工具时千万别拿微米直接当坐标传进去。

第三条：对象 ID 与静态工厂。每个数据库对象有个 uint32 的 `getId()`，跨引用不存裸指针而存 ID（模板包装是 `dbId<T>`），序列化时 ID 就是外键。反查用各类型的静态方法：`dbInst::getInst(block, oid)`、`dbNet::getNet(block, oid)`、`dbMaster::getMaster(lib, oid)` 这一族。创建也走静态工厂：`dbInst::create(block, master, name)`、`dbNet::create(block, name)`、`dbRow::create(...)`，改属性用 setter，比如 `inst->setLocation(x, y)`、`inst->setOrient(...)`、`inst->setPlacementStatus(...)`，rsz 插一个缓冲器的底层动作就是 create 加 setLocation 加改连接这一串。

持久化机制前面章节提过，这里补工程细节：`dbDatabase::write(ostream)` 和 `read(istream)` 做全量序列化，文件头两个魔数展开是 "ATHE" 和 "NADB"，后面跟 schema 版本（当前 major 0、minor 146），读入时先验魔数再验版本。序列化引擎是 `include/odb/dbStream.h` 的 dbOStream/dbIStream，每个 dbXxx 类的 operator<< 和 operator>> 由代码生成器产出。schema 版本号在 `src/db/dbDatabase.h` 里是一部活历史，注释记录着每次结构变更，比如 rev 118 那条写着 dbTech 从 dbBlock 移到 dbChip，rev 93 写着 dbGDSLib 挂上 dbDatabase，考古很方便。

进出口的读写器最后过一遍。LEF 进：`odb::lefin` 类（`include/odb/lefin.h`），`createTech`、`createLib`、`createTechAndLib` 三个入口分别建工艺、建库、两者都建，还有对应的 update 系列做增量更新；DEF 进：`odb::defin` 类，构造时给模式（DEFAULT、FLOORPLAN、INCREMENTAL、THREE_D_BLOX），`readChip` 执行读入，FLOORPLAN 模式只读行和边界不读布线，ORFS 早期阶段用它提速；DEF 出：`odb::DefOut`，默认按 DEF 5.8 写；LEF 出：`odb::lefout`，其中 `writeAbstractLef` 专门生成宏的抽象 LEF（generate_abstract 流程的底层）。Tcl 命令分两层要分清：odb 独立使用时命令带 `odb::` 前缀（`odb::read_lef` 这类，SWIG 直接导出）；完整 openroad 里无前缀的 `read_lef`、`read_def`、`read_db`、`write_db` 是 ord 层在 `OpenRoad.tcl` 里另定义的门面，上一章讲过了。Python 侧的形态是 `openroad.odb` 包，主接口文件 `src/swig/common/odb.i`。

## 术语与源码对照

**dbMaster/dbInst** 是单元模板与实例的关系；**dbNet** 是线网，信号线挂 dbWire、电源线挂 dbSWire；**dbBTerm/dbITerm/dbMTerm** 分别是块端口、实例引脚、模板引脚三级端子；**dbSet** 是数据库表的有序视图容器；**DBU** 是整数坐标单位；**schema 版本**控制 .odb 文件的读写兼容；**物理层次**（block 嵌套）与**逻辑层次**（dbModule 系）并行存在。源码对照：聚合头在 `workspace/repos/OpenROAD/openroad/odb/include/odb/db.h`，真实类声明在 `openroad/odb/src/db/` 一类一文件，dbSet 在 `include/odb/dbSet.h`，读写器在 `src/lefin/`、`src/defin/`、`src/defout/`、`src/lefout/`、`src/gdsin/`、`src/gdsout/`，序列化在 `src/db/dbDatabase.cpp` 与 `include/odb/dbStream.h`，迭代与取块的真实用例在 `openroad/tap/src/tapcell.cpp`，odb 自己的 Tcl 命令在 `src/swig/tcl/odb.tcl`。至此第 04 部分完结，第 05 部分按流程顺序逐个拆引擎，每个引擎都是在这套对象图上做读写的算法。
