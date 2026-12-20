# 阶段B：正式厨房命名迁移

阶段B已完成四个正式厨房与上菜入口的命名迁移，没有拆分职责、改玩法、改数值或调整美术。阶段A基线保存于本地提交`a22245b`；逐批验证后分别提交，便于定位和回退。

## 已完成的名称

| 原脚本 | 当前脚本 | 主场景节点 |
| --- | --- | --- |
| `Scripts/Kitchen/TestItemDefs.gd` | `Scripts/Kitchen/ItemDefinitions.gd` | 无；全局类型同步改为`ItemDefinitions` |
| `Scripts/Kitchen/TestCooker.gd` | `Scripts/Kitchen/CookingStation.gd` | 切台`TestCooker` → `CuttingStation`，烤台与磨台节点名保留 |
| `Scripts/Kitchen/TestTable.gd` | `Scripts/Kitchen/PrepTable.gd` | `TestTable` → `PrepTable`，已有`PrepTableA/B`保留 |
| `Scripts/Orders/TestServingCounter.gd` | `Scripts/Orders/ServingCounter.gd` | `TestServingCounter`及2～5 → `ServingCounter`及2～5 |

配套场景改名：

- `Scenes/Restaurant/test_cooker.tscn` → `cooking_station.tscn`
- `Scenes/Restaurant/test_table.tscn` → `prep_table.tscn`
- `Scenes/Restaurant/test_serving_counter.tscn` → `serving_counter.tscn`

四个脚本的`.gd.uid`随文件迁移且内容不变，场景UID和节点unique_id保持。`CookingStation`、`PrepTable`、`ServingCounter`没有新增`class_name`。正式代码、教学布局与引导目标、`LevelRefs`、设施购买工厂、专项验证脚本和格式化场景加载均已使用新路径。

`CookingStation`是通用加工脚本，`CuttingStation`是切台实例节点，不能拿前者当作`get_node()`路径。备菜工作台与客人上菜槽位也分别使用`PrepTable`和`ServingCounter`。

## 清单与历史记录

最新的[代码清单](当前代码清单/code_inventory.tsv)与[引用清单](当前代码清单/naming_references.json)由`tools/build_code_inventory.py`生成，显示当前文件路径、迁移状态和逐文件匹配行号。

`Docs/阶段A清单/`与[阶段A映射](代码命名映射表_阶段A.md)保留为迁移前快照，不覆盖。旧设计稿、清理记录中的旧名称也保留历史语境；当前协作说明、命名规范、厨房规范及交接已更新。

暂未迁移`FixedBarrelBlocker`和`PrototypeMap`，后续可分别处理。`ItemPushDebug`确实是调试绘制，保留其名称和功能。

## 验证结果

| 检查 | 结果 |
| --- | --- |
| 四批Godot导入 | 全部退出0；导入日志无SCRIPT ERROR/ERROR/FAIL |
| 分批专项回归 | 菜品3/3；加工台4/4，另加节点引用1/1；备菜台4/4；上菜台4/4 |
| 完整默认回归 | 22/22通过，154.23秒，退出码0，包含连续教学、宴会、盘子、自动送水、设施购买与履带投料 |
| 内容不变检查 | 与阶段A逐文件对比492份运行脚本、场景与UID，除明确名称/路径替换外没有意外变化 |
| 资源导出 | Godot原生Windows Release导出成功，日志无功能错误 |
| PCK资源验证 | 72项通过，涵盖正常开局、三盘四桶、新节点路径、购买设备实例化、菜品、动态设施及音频 |
| 独立原生程序 | 仅EXE/PCK复制到独立目录，在本机Vulkan环境图形启动并正常退出，日志无功能错误 |

`validate_normal_demo_entry.gd`新增了`LevelRefs.station_paths`全量可解析检查，避免改名后设施文件存在但共享节点引用遗漏。

17个默认套件仍记录已有的退出时资源释放警告，这些警告保留在报告中，未通过改名掩盖或宣称消失。独立EXE的启动检查不替代完整七日人工试玩；PCK内功能检查通过编辑器引擎加载实际导出的资源包执行。

本地检查记录（Git忽略）：

- 工程目录`_artifact_work/stage_b/full/report.json`：完整22项报告。
- 仓库根目录`artifacts/phase_b_rename_invariants.json`：492文件对比结果。
- `artifacts/phase_b_export.log`、`phase_b_pack_verify.log`、`phase_b_native_start.log`：导出、资源包和原生程序日志。

## 根目录运行文件

仍使用原仓库根目录的`NewDrunkeryRealtime.exe`与`NewDrunkeryRealtime.pck`，没有增加启动器或新的下载方式。EXE为104403968字节，PCK为36021124字节，均低于GitHub普通文件100 MiB上限。

新导出EXE与原EXE字节一致（引擎模板不变）；游戏代码和场景变更体现在已重建的PCK中。

SHA-256：

```text
6375B378F9905493CE40350A6F0E0E6D8F80872509B73FCDD7289116AC61DD72  NewDrunkeryRealtime.exe
F30F035CF815B65444E67F05BFAB99BEF7AD1D9EC8BE2004F96B662982F5B694  NewDrunkeryRealtime.pck
```

## 本地提交与后续边界

| 提交 | 内容 |
| --- | --- |
| `a22245b` | 阶段A实际映射、统一回归与基线 |
| `698cee4` | 菜品定义脚本及引用改名 |
| `3ff984c` | 加工脚本、切台场景与节点引用迁移 |
| `7567259` | 备菜工作台脚本、场景与节点引用迁移 |
| `1e4a3fd` | 上菜柜台、五个桌位节点及旧资源标签迁移 |

本轮只完成本地阶段B，不推送GitHub。阶段C的交付自动化与版本显示，以及阶段D的职责拆分，尚未实施。
