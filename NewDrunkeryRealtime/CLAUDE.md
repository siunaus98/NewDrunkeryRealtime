# 项目协作与维护说明

当前项目：Godot 4.8 Stable、Forward+、GDScript，入口为 `Scenes/Main/game_start.tscn`。实际工程位于仓库下的 `NewDrunkeryRealtime/`，视口1920×1080，采用viewport缩放。

先看 [当前交接](Docs/新对话开发交接_2026-12-16.md) 与 [文档索引](Docs/README.md)。日期较早的设计原稿只用于背景；实际行为以当前代码和最新确认规则为准。历史实施笔记已归入Git历史，见清理记录。

## 架构

- `Main.gd` 消费标题界面写入的 `SceneTree` 元数据 `run_setup`，进入正式局或教学。
- `InputBindings` 与 `AudioManager` 是 `project.godot` 中已有的autoload；跨系统引用通过场景内 `LevelRefs` 获取，不应无故增加全局单例。
- 玩家行为拆为 `RefCounted` 控制器；`RealtimePlayer` 持有交互、战斗、技能、搬运等对象。沿用现有职责边界。
- `RunProgressionState` 保存跨天金币、经验、菜单、祝福与事件；`LevelContext` 保存单日运行状态。关卡流程由 `LevelFlowController` 及其协作控制器负责。
- 设施从 `FacilityCatalog` 或正式场景创建；新增投料接口遵循 [设施自动投料接口](Docs/设施自动投料接口.md)。
- 菜品与食材数据由 `ItemDefinitions.gd` 管理；正式设施为`CookingStation`、`PrepTable`、`ServingCounter`，已完成阶段B命名迁移。主场景切台节点为`CuttingStation`，上菜台为`ServingCounter`及2～5，相关路径通过`LevelRefs`获取。旧文档里的Test前缀是历史名称。
- 阶段D：`OrderManager`持有权威订单，`OrderSnapshot`构建深拷贝，`OrderPromptState`只持有UI副本；`ServiceDayOrders`构建每日订单配置，流程控制器负责阶段和地图机制调用；`CookerItemView`只绘制物品，不修改加工状态或产量。

## 修改约定

- 中文沟通。用户要求先讨论时不实装；确认实装后持续完成并报告实际验证范围。
- Tab缩进、snake_case方法与变量、PascalCase脚本文件名。信号表示已发生的事件，重复连接前检查。
- 阅读 [文本与场景修改硬约束](Docs/文本与场景修改硬约束.md)。保存UTF-8，修改场景后核对节点路径与资源引用，避免中文污染。
- 不因文件名包含test、demo或generated就删除；检查正式引用、动态加载路径和回归依赖。
- SVG是当前美术源文件，保持图标等比例。保留在用资源的`.import`和脚本`.uid`，删除资源时成对清理孤儿文件。
- 不回滚其他人的修改。旧版本、日志、截图、导出和工具下载放在Git忽略目录；个人存档不随仓库清理而删除。

## 验证

基础检查：`godot --headless --path . --import --quit`、`godot --headless --path . --quit`、`git diff --check`。

资源审计：`godot --headless --path . --script res://tools/audit_resources.gd`。

专项及批量运行说明见 [测试目录](tools/README.md)。每次同时核对退出码与日志中的断言、SCRIPT ERROR和ERROR；引擎返回0不等于验证通过。仅停止本次创建的验证进程。

交付使用`tools/build_release.ps1`，读取共享清单（阶段D起23项）、导出根目录EXE/PCK、启动独立目录副本并生成哈希清单。修改游戏后不要沿用旧运行文件。

交付源码必须先提交，构建前后检查脏源码和HEAD；只有首次完整通过才生成ready的根目录`build_manifest.json`和`SHA256SUMS.txt`。生成物与源码分为两个提交。推送后运行`tools/verify_github_zip.ps1`验收原仓库Download ZIP，完整步骤见`Docs/工程交付收尾.md`。

已知局限：部分集成脚本退出时有资源未释放警告；真实七日平衡仍需要人工试玩，不能用资源检查代替。
