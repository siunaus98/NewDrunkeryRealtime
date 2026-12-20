# 阶段D：职责边界与验证

本轮按订单/显示、营业流程/客人生成、设施规则/表现三个区域拆分。不改变玩法规则、计时、奖励、随机选择顺序、场景节点与存档位置。保留已有的CustomerArrivalController、CustomerArrivalSchedule、CustomerArrivalTraffic、CookerProgressView，不重复实现。

## 实施前的状态归属与接口

| 区域 | 权威状态拥有者 | 拆出的职责与公开接口 | 保留在原模块 |
| --- | --- | --- | --- |
| 订单快照与提示 | OrderManager持有真实订单、客人、耐心和宴会时钟 | OrderSnapshot.build接收订单、客人及派生数值，返回深拷贝；OrderPromptState.replace_waiting/replace_active/update_progress维护显示副本 | 接单、上菜、奖励、过期、逐道晋级和信号发射 |
| 每日客人配置 | RunProgressionState持有跨日菜单/成长；CustomerArrivalController持有来客随机流和队列 | ServiceDayOrders.build接收当天选项、成长状态、BOSS计划及配置值；remap_targets接收菜组与开放桌数；不持有场景或流程控制器 | 营业状态切换、计时、BOSS转场、地图机制configure调用与HUD刷新 |
| 加工台表现 | CookingStation持有物品、进度、成熟度和产量 | CookerItemView.update_item接收显示节点、配置和物品快照；只修改显示节点 | 加工/取放/装盘、祝福、进度阈值、产量与暂停规则 |

协作者不保存对宿主流程控制器的强引用。表现模块不修改订单、加工状态或产量。原有公开方法及验证入口保留，避免其它系统被迫同时迁移。

## 验证计划

1. 增加专项验证：快照与嵌套配方隔离、同桌逐道提示顺序、耐心信号只更新显示副本；不同天数和BOSS配置生成的来源保护与桌位；加工视图不改物品数据。
2. 每一批运行对应现有回归，失败时先定位接口差异，不修改数值以迁就测试。
3. 运行完整维护组与相关专项，执行Godot导入/启动并读取日志。
4. 使用Godot原生导出同步根目录EXE/PCK，检查动态资源和独立程序启动。

阶段A、B历史清单保留，当前代码清单在实施完成后重建。本轮只在本地保存提交，远程推送单独处理。

## 实施结果与阶段边界

四个协作者已接入正式运行路径，不是闲置工具。`LevelFlowController`的每日菜组构建从约90行缩为调用生成器、配置地图机制和映射桌位；操作顺序保留。其原有对外方法保留委托入口，客人到达控制器的随机流、队列与计时不迁移。

订单与提示专项4/4通过；营业配置与加工表现专项5/5通过。新增`validate_responsibility_boundaries.gd`包含134项检查，已通过并登记到共享回归清单，默认维护组由22项增至23项。当前库存清单为232个正式脚本、35个场景、181个专项验证脚本。

本次版本递增为`0.1.0-playtest.3`，用于区分职责拆分前后的包。`FixedBarrelBlocker`和`PrototypeMap`历史命名不在本次职责拆分范围内。

三个拆分提交：`7ae54b6`（订单/显示）、`8c9c97b`（每日客人配置）、`167efa2`（加工表现）。源码和测试登记提交为`47545b6`，以下运行文件从该干净源码提交导出。

## 最终验证与交付

| 检查 | 结果 |
| --- | --- |
| Godot导入 | 新脚本及UID生成成功，无功能错误 |
| 完整维护回归 | 23/23一次通过，537.02秒；本次设置`-RegressionRetries 0`，没有自动重试 |
| 拆分前后生成器等价 | 从阶段D前提交`6a04f90`读取原构建函数，固定相同随机种子与初始成长状态；7天×4配置（正常、快速验证、简报预览、教学）的28组完整菜组与成长快照一致 |
| 新增边界专项 | 源码运行134项通过；在实际导出PCK中运行同一134项也通过 |
| 实际导出资源包 | 77项开局/资源检查通过，覆盖版本标签、四个新模块、三盘四桶、设施节点、购买设备、菜品及音频 |
| 独立原生程序 | 仅EXE/PCK放入独立目录，本机NVIDIA Vulkan图形启动并正常退出；启动日志无功能错误 |
| 文件大小 | EXE 104403968字节，PCK 36028024字节，均低于GitHub普通文件100 MiB上限 |

5个维护套件仍记录已有的退出时资源释放警告，保留于报告的`cleanup_warnings`字段。本次未把它们认定为已修复；自动检查也不能代替完整七日人工试玩。PCK功能检查使用编辑器引擎加载实际导出的PCK，独立EXE另做图形启动检查。

重现完整交付，在仓库根目录运行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\NewDrunkeryRealtime\tools\build_release.ps1 -Output _artifact_work/release-stage-d -RegressionRetries 0
```

主要本地证据（Git忽略）：

- `NewDrunkeryRealtime/_artifact_work/release-stage-d/regressions/report.json`：23项完整回归。
- 同目录上层`release_manifest.json`：源提交、版本、导出检查及哈希；`native/startup.log`：独立程序图形日志。
- `artifacts/stage_d_equivalence.log`：28组拆分前后对照。
- `artifacts/stage_d_pack_verify.log`、`stage_d_packed_boundaries.log`：PCK实际加载检查。

根目录运行文件SHA-256：

```text
DF789F3FE1CE63251A0C3C634478AD725C18C130798B9E50443F7189A5224CEC  NewDrunkeryRealtime.exe
216F1D9CF6CDE0826A22D7CD4BE2F14EB316343545CDB2C418EEED2B7B41C4FA  NewDrunkeryRealtime.pck
```

后续修改订单时先确认它属于真实状态、只读快照还是提示缓存；修改每日客人规则时进入`ServiceDayOrders`/既有来客调度器；修改加工台外观时进入`CookerItemView`/`CookerProgressView`，不要将数值逻辑搬入表现模块。
