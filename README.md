# NewDrunkeryRealtime

沙漠题材的实时料理经营与战斗肉鸽游戏，融合食材采集、厨房生产、客人服务和局内成长。合作玩法是设计方向；当前可玩 Demo 主要围绕单人流程、设施交互和经营节奏进行测试。

当前项目使用 **Godot 4.8 Stable（Steam）**，默认采用 **Forward+** 渲染。当前试玩版本为 **0.1.0-playtest.6**。

## 下载游玩（无需Godot）

在本仓库点击 **Code → Download ZIP**，完整解压后，双击根目录的 **NewDrunkeryRealtime.exe** 即可运行，无需安装或导入Godot。

**NewDrunkeryRealtime.pck** 是游戏资源包，必须与EXE放在同一目录。工程源码也包含在同一个下载包的 `NewDrunkeryRealtime/` 文件夹内。

根目录`build_manifest.json`记录程序对应的源码提交与版本，`SHA256SUMS.txt`提供EXE/PCK校验值。开发交付流程见[工程交付收尾](NewDrunkeryRealtime/Docs/工程交付收尾.md)。

目前提供Windows 64位版本，使用Godot原生Release导出，没有自制启动器。EXE与资源包分开存放，使每个文件都符合GitHub普通文件的大小上限。未签名程序可能被Windows显示为未知发布者。

## 当前内容

- 七日经营流程，包含夜间规划、白天备菜与营业，以及第四日、最终日的 BOSS 宴会。
- 料理区、三个常规战斗区和 BOSS 战斗区；支持采集、狩猎、切、烤、磨、酿酒、组合、装盘、上菜及清洗盘子。
- 酒水、小菜、主菜和甜品，以及初级、中级、高级配方与独立的 BOSS 料理。菜单、图鉴可查看配方和基础金币、经验收益。
- 每日菜谱解锁、自定义营业菜单、“有味”菜单奖励，以及帮助提前备菜的“今日热菜”。
- 普通客人、逐道点单的精英客人和共享耐心的 BOSS 团体客人；支持额外招待甜品。
- 池饱饱的“幸运骰子”被动、冲刺、小技能、大技能，以及通用和角色专属祝福；一局最多获得一个终极祝福。
- 第二位可选角色梵倪拉：神权回收、五种轮换神力、宴会大招与各六种强化；当前使用临时角色美术，数值仍需试玩调整。
- 第三位可选角色纳芙蒂蒂：生命与魔力平衡、消耗生命的狩猎冲刺、范围斩击与各六种强化；当前使用临时角色美术。
- 第一／三／五日营业后选择明示的全局强化与代价，恶作剧之神提供永久交易；同档已展示的代价不重复出现。
- 声望初始与上限1000，跨日保留，上菜及完美营业可恢复。BOSS超时按秒扣分并逐步加重，累计一分钟基础损失510点。
- 可搬运设施、履带运输与自动投料、自动上菜、微型传送门、培养皿、火神炉等设施，以及按设施分类的专属强化。
- 夜间 NPC 事件、设施商店、图鉴、说明书、祝福与效果查看、可自定义按键和音乐音效。
- 合并为连续流程的教学关卡。

### 菜单与备菜

第一日使用固定菜单，后续每日营业结束按规则解锁新菜谱。玩家从本局已解锁的菜品中搭配 **3 道酒水、2 道小菜、2 道主菜**，并可选 **1 道甜品**；随天数推进，菜单需要满足相应的中高级菜品要求。

“有味”根据菜单涉及的食材种类和菜品等级提供奖励；最终日的菜单挑战还影响上菜能量获取和魔力自然恢复。BOSS 指定菜品会在菜单中显示锁定标识。

最终菜单确认后，每日选出 2 道热菜，菜单规划时不预览。每次点单有 50% 概率从热菜中等概率抽选，剩余分支按当日等级比例点单，也可能额外抽中热菜；两道热菜的实际点单次数不强制均分。白天开始时先展示热门卡片约 2 秒，再缩小至左下角：常驻版仅保留“今日热菜”标题、菜品图标及完整配方，方便备菜。甜品配方另在右上方常驻显示。

### 营业与 BOSS 宴会

普通营业结束后进入收尾：所有已入座客人保留，尚未点单者仍可点单，耐心流失逐渐加快，自然超时照常损失声望。最后5秒有未完成服务时停止新增来客；否则将原定最后5秒内到达的最后一位客人提前至剩余5秒。每次成功上菜即可获得该道菜的金币和经验。

单人初始3个盘子，每增加一位玩家增加1个；夜间商人常驻出售额外瓷盘，价格150金币起，每次购买后涨100。失败组合的垃圾不需要新盘子，食材仍消耗。

BOSS 日营业结束后有 30 秒收尾缓冲，停止新增普通客人和传单招客，已接订单保留。随后播放宴会入场转场，右侧营业时间条切换为整场共享耐心倒计时；宴会成员只使用空闲干净的桌位，无座位时继续候场并消耗耐心。

| 宴会 | 客人数 | 菜品总数 | 初始共享耐心 |
| --- | --- | --- | --- |
| 第四日 | 3 位 | 7 道 | 210 秒 |
| 第七日 | 5 位 | 10 道 | 240 秒 |

各桌独立推进订单，主宾的专属料理无需等待随从完成。全部订单完成后宴会结束。团体客人拒绝冰水，可以接受甜品，所有耐心恢复效果仅发挥正常效果的 10%。

### 设施与成长

玩家可以调整厨房动线，通过履带连接运输路线。履带购买“自动交互”强化后，出口可向合法设施投入物品，或向出口对准的客人桌上菜。脏盘子会占用餐桌，玩家可以叠拿后集中清洗。

商店强化按设施分类，仅显示当前已拥有设施的相关项目。角色与祝福、设施专属强化、夜间事件共同构成本局的成长选择。

## 开发者：从源码运行

使用 **Godot 4.8 Stable**。当前本机版本为 `4.8.stable.steam.6b1d9928d`，项目配置声明 Godot 4.8。

1. 克隆仓库，在 Godot 项目管理器中导入 `NewDrunkeryRealtime/project.godot`。
2. 首次打开时等待 Godot 导入素材。
3. 按 **F5** 运行项目，从主菜单选择“开始”进入正常流程，或选择“教学模式”。主场景为 `Scenes/Main/game_start.tscn`。
4. 开始营业前，面对空组合台按 **K** 打开菜单；菜单界面会显示“开始营业”及 **L** 按键提示。

Windows PowerShell 命令行启动示例（按本机安装位置修改 `$godotExe`）：

```powershell
$godotExe = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
& $godotExe --path .\NewDrunkeryRealtime
```

如果 Forward+ 启动异常，可临时使用兼容模式，不必修改项目配置：

```powershell
& $godotExe --path .\NewDrunkeryRealtime --rendering-method gl_compatibility
```

## 基本操作

| 按键 | 功能 |
| --- | --- |
| WASD | 移动；菜单中也可使用方向键导航 |
| J | 拾取 / 放下 / 上菜 / 清洗 |
| K | 交互 / 加工 / 搬运设施；面对空组合台查看菜单；菜单中返回 |
| L | 轻攻击，按住蓄力重攻击；搬运时转向；菜单中开始营业或刷新 |
| 空格 | 游戏中冲刺；菜单中选择 / 确认 |
| U / I | 小技能 / 大招 |
| Tab | 收展订单；支持的界面中切换简述 / 详细说明 |
| Q / E | 订单超宽时逐个滑动；菜单中切换分类 |
| Esc | 暂停 / 返回，可进入设置等页面 |

以上为默认绑定，可在主菜单或暂停菜单的设置中自定义。具体设施操作以游戏内提示为准。

## 验证

项目在 `tools/` 中提供独立的 Godot 验证脚本。在仓库根目录运行，例如：

Windows统一回归入口（维护中的23项套件，日志与JSON报告写入工程的`_artifact_work/regressions/`）：

```powershell
& .\NewDrunkeryRealtime\tools\run_regressions.ps1 -Godot 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
```

实际模块清单、历史命名迁移表和阶段A验证范围见[阶段A工程基线](NewDrunkeryRealtime/Docs/代码命名映射表_阶段A.md)。专项验证示例：

```powershell
& $godotExe --headless --path .\NewDrunkeryRealtime --script res://tools/validate_banquet_and_popular.gd
& $godotExe --headless --path .\NewDrunkeryRealtime --script res://tools/validate_popular_recipe_hud.gd
& $godotExe --headless --path .\NewDrunkeryRealtime --script res://tools/validate_normal_demo_entry.gd
& $godotExe --headless --path .\NewDrunkeryRealtime --script res://tools/validate_daily_menu_planner.gd
& $godotExe --headless --path .\NewDrunkeryRealtime --script res://tools/validate_facility_item_inputs.gd
```

这些脚本分别覆盖宴会与热门点单、配方 HUD、正常开局、菜单规划和设施投料。其他脚本还覆盖履带、碰撞、教学、技能、祝福和经济等机制。自动检查之外，仍需实际游玩检验节奏、布局和操作体验。临时 BOSS 试玩菜单、外部启动器及其专用测试代码已移除；开发者仍可使用显式的 `-- --test-day=N` 参数检查正式天数流程。

## 目录

```text
NewDrunkeryRealtime/
  project.godot   Godot 项目配置
  README.md      项目内快速启动说明
  Scripts/       游戏逻辑与界面脚本
  Scenes/        场景
  ArtResource/   美术资源
  Audio/         音乐、音效及来源说明
  Docs/          设计文档、开发记录与约定
  tools/         资源审计、回归与音频维护工具
```

Godot 缓存、本地存档、测试日志、历史备份、调试截图与导出产物由 `.gitignore` 排除；资源的 `.uid` 和 `.import` 配置保留在版本管理中。当前资源规模使用普通 Git，无需 Git LFS。

维护入口：[文档索引](NewDrunkeryRealtime/Docs/README.md)、[回归工具说明](NewDrunkeryRealtime/tools/README.md)、[仓库清理记录](NewDrunkeryRealtime/Docs/临时试玩入口与旧测试清理_2026-12-18.md)。已清理的历史源码与文档可从提交`d31fa35`恢复。

根目录程序使用Godot内置Windows导出模板生成EXE与PCK，预设随源码保存。重建方法见 [Windows导出与分发](NewDrunkeryRealtime/Docs/Windows导出与分发.md)。

## 素材与许可

本仓库已公开供查看与协作，目前未授予项目整体的开源使用许可。第三方音频的来源与许可记录见 [音频说明](NewDrunkeryRealtime/Audio/README.md)；第三方素材仍遵循各自许可。
