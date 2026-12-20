# 代码命名映射表：阶段 A 基线

这张表记录当前已经确认的正式运行代码入口，以及后续命名整理的目标。阶段 A 只建立基线，不移动文件、不改类名、不改变玩法。

**后续状态：四个Test前缀入口已在阶段B迁移。本文与`阶段A清单/`保留为迁移前快照，当前名称及验证结果见[阶段B记录](阶段B_正式厨房命名迁移.md)，最新清单见[当前代码清单](当前代码清单/code_inventory.tsv)。**

基于本地提交 `1d14f84` 后的工作树扫描：228个正式GDScript、35个场景、180个`validate_*.gd`，维护中的默认回归为22项（1项审计与21项专项）。完整清单见 [代码清单](阶段A清单/code_inventory.tsv)，逐文件引用及行号见 [命名引用清单](阶段A清单/naming_references.json)。

## 已确认的正式脚本

| 当前路径/名称 | 当前实际职责 | 目标名称 | 处理方式 | 风险 |
| --- | --- | --- | --- | --- |
| `Scripts/Kitchen/TestItemDefs.gd` (`TestItemDefs`) | 正式食材、配方、菜品 ID 和菜品纹理定义 | `ItemDefinitions.gd` (`ItemDefinitions`) | 后续改名；先更新所有 `preload`、`load`、类名和验证脚本 | 高：70 个运行时代码文件、99 个工具文件直接包含符号 |
| `Scripts/Kitchen/TestCooker.gd` (`TestCooker`) | 正式加工台的加工状态、输入和完成物品 | `CookingStation.gd` (`CookingStation`) | 后续改名；先确认场景节点和设施工厂引用 | 高：3 个运行时代码文件、4 个场景文件、22 个工具文件直接包含符号 |
| `Scripts/Kitchen/TestTable.gd` (`TestTable`) | 正式备菜工作台的放置物品和交互逻辑 | `PrepTable.gd` (`PrepTable`) | 不改成客人桌；先更新节点名、场景文件名和引用 | 高：3 个运行时代码文件、2 个场景文件、11 个工具文件直接包含符号 |
| `Scripts/Orders/TestServingCounter.gd` (`TestServingCounter`) | 正式上菜柜台、订单槽位和客人上菜交互 | `ServingCounter.gd` (`ServingCounter`) | 与备菜工作台分开处理 | 高：2 个运行时代码文件、2 个场景文件、25 个工具文件直接包含符号 |
| `Scripts/Restaurant/FixedBarrelBlocker.gd` | 单格可搬运酒桶、装填与取酒 | `DrinkBarrel.gd` | 旧名称中的Fixed与当前可搬运行为不符，后续单独迁移 | 中：1个场景与2个工具文件包含符号 |
| `Scripts/Core/PrototypeMap.gd` | 正式地图、格子及区域查询 | `WorldMap.gd` | 地图节点和LevelRefs一起迁移，优先级低于厨房 | 高：4个运行时代码文件、1个场景与56个工具文件包含符号 |
| `Scripts/Player/ItemPushDebug.gd` | 推动物品碰撞范围的调试绘制 | 保留 | 确实属于调试显示，不能只因Debug名称删除或改成玩法名 | 不迁移 |
| `Scripts/Facilities/FacilityCatalog.gd` | 正式设施定义和动态设施工厂 | `FacilityCatalog.gd` | 保留 | 低 |
| `Scripts/Audio/AudioManager.gd`（当前项目自动加载） | 音乐、音效资源和播放入口 | `AudioManager.gd` | 保留 | 低：跨系统调用多，但职责清晰 |
| `tools/audit_resources.gd` | 资源完整性与排除项检查 | `audit_resources.gd` | 保留为工具脚本 | 低：不属于运行时逻辑 |

### 命名原则

- `Test` 只用于一次性验证、实验场景或测试专用数据。
- 正式运行时使用的定义、设施和场景逻辑不能继续使用 `Test` 前缀。
- 改名必须同时覆盖文件名、类名、场景脚本路径、`preload`/`load`、验证脚本和文档。
- 不因为文件名含有 `Test` 就移动或删除；先确认它是否是正式运行路径。

## 模块基线

| 模块 | 当前目录/入口 | 阶段 A 结论 |
| --- | --- | --- |
| 菜品与加工 | `Scripts/Kitchen/` | 先处理 `TestItemDefs`、`TestCooker` 的正式命名；暂不拆分数据和运行状态 |
| 设施 | `Scripts/Facilities/` | 以 `FacilityCatalog.gd` 作为定义和工厂入口；设施特有交互留在设施脚本 |
| 客人、订单与宴会 | `Scripts/Orders/OrderManager.gd`、`CustomerArrivalController.gd`、`CustomerArrivalSchedule.gd`、`CustomerArrivalTraffic.gd`、`BossBanquetDefs.gd`、`DailyPopularDishes.gd` | 已有独立到店/调度/规则对象，后续沿用，不重复新建同职责控制器 |
| 场景和跨日流程 | `Scripts/Core/Main.gd`、`LevelRefs.gd`、`LevelContext.gd`、`LevelFlowController.gd`、`RunProgressionState.gd`、`RunSetupController.gd` | 状态已经有跨日/单日边界，阶段A只登记 |
| 玩家行为 | `Scripts/Player/RealtimePlayer.gd`、`PlayerInteractionController.gd`、`PlayerFacilityCarryController.gd` | 沿用已有RefCounted控制器拆分 |
| 战斗与采集 | `Scripts/Battle/`、`Enemies/`、`Forage/`、`Hazards/` | 不参与本轮改名，完整路径见清单 |
| 成长与教学 | `Scripts/Progression/`、`Scripts/Tutorial/` | 夜间、奖励、祝福与教学保持现有入口 |
| 界面 | `Scripts/UI/` | UI 只负责显示和输入转发；不在阶段 A 修改职责 |
| 音频 | `AudioManager` 自动加载 | 维持单一播放入口 |
| 验证工具 | `tools/` | 统一由 `run_regressions.ps1` 调度；Python入口保留，专项脚本仍可单独运行 |

## 阶段 A 的引用统计方法

下表是当前代码与场景的实际引用基线。正式改名前，另外检查`*.tres`、`*.cfg`、文档及小写场景路径，避免漏掉迁移说明和动态引用。

| 符号 | 运行时代码文件数 | 场景文件数 | 工具文件数 | 责任范围 | 状态 |
| --- | ---: | ---: | ---: | --- | --- |
| `TestItemDefs` | 70 | 0 | 99 | 菜品与加工模块 | 已确认是正式入口 |
| `TestCooker` | 3 | 4 | 22 | 菜品与加工模块 | 已确认是正式入口 |
| `TestTable` | 3 | 2 | 11 | 备菜工作台模块 | 已确认不是客人桌 |
| `TestServingCounter` | 2 | 2 | 25 | 订单与上菜模块 | 已确认是正式入口 |

统计口径是区分大小写的符号文本匹配，包含定义文件（若包含符号本身），不包含文档、缓存和小写场景路径；它是迁移线索，不等于完整依赖图。运行时列只扫描 `Scripts/**/*.gd`，场景列只扫描 `Scenes/**/*.tscn`，工具列扫描 `tools/**/*.gd`；同一文件中出现多次仍计为一个文件。JSON清单列出了实际文件与匹配行号。表中的责任范围不是成员分工。

查看当前清单：在工程目录运行 `python tools/build_code_inventory.py`，结果写入`Docs/当前代码清单/`。阶段A清单保留为历史快照，不覆盖。重命名时还必须搜索以下实际场景路径并保留`.uid`与场景UID：

- `Scenes/Restaurant/test_cooker.tscn` → `cooking_station.tscn`；主场景`TestCooker`节点建议另改为`CuttingStation`，区分烤台与磨台。
- `Scenes/Restaurant/test_table.tscn` → `prep_table.tscn`；主场景`TestTable`节点改为`PrepTable`，已有`PrepTableA/B`保留。
- `Scenes/Restaurant/test_serving_counter.tscn` → `serving_counter.tscn`；`TestServingCounter`及2～5节点同步去掉Test。

`TestCooker`、`TestTable`、`TestServingCounter`目前没有`class_name`，只迁移文件与preload别名，不额外注册全局类。`TestItemDefs`已注册`class_name`，需要同步全局类型名。节点名更改必须覆盖`LevelRefs`默认NodePath及教学/验证里的硬编码路径。

## 统一回归入口

项目已有 `tools/run_playtest_regressions.py`，阶段 A 将其登记为维护中的统一回归调度器，并新增不依赖 Python 的 Windows 入口 `tools/run_regressions.ps1`。两个入口读取同一份 `tools/regression_suites.json`，默认运行维护中的22项套件：

- `tools/audit_resources.gd`
- 21 个已纳入维护范围的 `tools/validate_*.gd`

每个脚本在独立的 headless Godot 子进程中运行。入口会保存日志、设置超时、汇总通过/失败结果并生成 `_artifact_work/regressions/report.json`；任一脚本失败时，统一入口返回非零退出码。历史专项脚本不会被自动发现或纳入默认回归。

在项目目录执行：

```powershell
$godotExe = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
& .\tools\run_regressions.ps1 -Godot $godotExe
```

专项检查仍可以直接执行，例如：

```powershell
& $godotExe --headless --path . --script res://tools/validate_banquet_and_popular.gd
```

统一入口只负责调度，不把专项断言合并成一个巨型脚本。新增专项通过后，显式加入`regression_suites.json`才会进入默认回归。`-List`可查看清单，`-Suites`可显式运行保留的历史专项。

本次验证：完整默认回归22/22通过，用时242.2秒，退出码0。部分脚本仍有退出时资源未释放警告，已独立保留在JSON报告的`cleanup_warnings`中；通过不表示日志完全无警告。原始报告位于工程目录`_artifact_work/stage_a/full/report.json`（Git忽略）。

入口本身已用临时探针验证：退出码0但打印`FAIL:`仍判失败；超时判失败且停止本次创建的进程；脚本缺失判失败；带空格的输出路径正常。探针执行后已删除，不进入默认清单。

## 导出与独立启动的基线命令

以下在仓库根目录运行。它们是现有Godot原生导出方式的可复制步骤，本轮只增加开发工具和文档，没有执行新的发布或改写根目录EXE/PCK。

```powershell
$godotExe = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
$repoPath = (Get-Location).Path
$projectPath = Join-Path $repoPath 'NewDrunkeryRealtime'
$exportLog = Join-Path $repoPath 'artifacts/stage-a-export.log'
New-Item -ItemType Directory -Force (Split-Path $exportLog) | Out-Null
$exportArgs = '--headless --path "{0}" --export-release "Windows Desktop" --log-file "{1}"' -f $projectPath, $exportLog
$exportProcess = Start-Process -FilePath $godotExe -ArgumentList $exportArgs -WindowStyle Hidden -PassThru -Wait
if ($exportProcess.ExitCode -ne 0) { throw 'Godot export failed' }
Get-Content -LiteralPath $exportLog
```

确认日志导出完成且无功能错误，再把根目录的`NewDrunkeryRealtime.exe`和`NewDrunkeryRealtime.pck`复制到没有工程的目录检查：

```powershell
$smokePath = Join-Path $repoPath 'artifacts/native-entry-check'
New-Item -ItemType Directory -Force $smokePath | Out-Null
foreach ($fileName in @('NewDrunkeryRealtime.exe', 'NewDrunkeryRealtime.pck')) {
    $sourcePath = Join-Path $repoPath $fileName
    if ((Get-Item -LiteralPath $sourcePath).Length -ge 100MB) { throw "GitHub size limit: $fileName" }
    Copy-Item -LiteralPath $sourcePath -Destination $smokePath -Force
}
$nativeLog = Join-Path $smokePath 'startup.log'
$nativeArgs = '--quit-after 120 --log-file "{0}"' -f $nativeLog
$nativeProcess = Start-Process -FilePath (Join-Path $smokePath 'NewDrunkeryRealtime.exe') -WorkingDirectory $smokePath -ArgumentList $nativeArgs -WindowStyle Hidden -PassThru -Wait
if ($nativeProcess.ExitCode -ne 0) { throw 'Native startup failed' }
Get-Content -LiteralPath $nativeLog
Get-FileHash -LiteralPath (Join-Path $repoPath 'NewDrunkeryRealtime.exe'), (Join-Path $repoPath 'NewDrunkeryRealtime.pck') -Algorithm SHA256
```

120帧启动检查只证明独立程序能创建并退出，不能代替手动点击开始、进入第一日的验收。完整交付还需要源码/导出文件同步和GitHub ZIP核验，留在后续交付阶段实现。

## 阶段 A 完成标准

- 映射表中的四个历史 `Test` 入口已经确认属于正式运行路径，另登记酒桶、地图及真实调试脚本。
- 统一入口能运行维护中的22项验证脚本和资源审计脚本，并明确排除历史专项脚本。
- 统一入口在全部通过时返回 0，任一失败时返回非零。
- 阶段 A 不改变游戏运行逻辑，也不移动正式脚本。
