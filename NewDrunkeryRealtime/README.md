# NewDrunkeryRealtime

沙漠题材的实时料理经营与战斗肉鸽游戏。当前包含七日经营、菜单规划与每日热门菜品、BOSS 群体宴会、角色与祝福成长、设施专属强化及教学模式。

完整的玩法介绍、默认操作、目录与许可说明见 [仓库首页 README](../README.md)。合作玩法是设计方向，当前主要验证单人流程和交互体验。

## 直接游玩

无需Godot：从[原GitHub仓库](https://github.com/siunaus98/NewDrunkeryRealtime)点击 **Code → Download ZIP**，完整解压后双击根目录的 **NewDrunkeryRealtime.exe**。其旁的 **NewDrunkeryRealtime.pck** 必须保留在同一目录。本目录是同包提供的工程源码。

程序由Godot原生Windows Release导出，采用EXE与独立资源包；导出步骤见 [Windows导出与分发](Docs/Windows导出与分发.md)。

## 开发者：引擎与源码启动

使用 **Godot 4.8 Stable（Steam）**；当前本机版本为 `4.8.stable.steam.6b1d9928d`。默认采用 **Forward+** 渲染。

1. 在 Godot 项目管理器中导入本目录的 `project.godot`，等待资源导入完成。
2. 按 **F5** 运行项目，从主菜单选择“开始”或“教学模式”。

在本目录下使用 Windows PowerShell 启动（按本机安装位置修改引擎路径）：

```powershell
$godotExe = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
& $godotExe --path .
```

需要临时切换兼容渲染时，在命令后添加 `--rendering-method gl_compatibility`。

## 验证

从本目录运行专项检查，例如：

```powershell
& $godotExe --headless --path . --script res://tools/validate_banquet_and_popular.gd
& $godotExe --headless --path . --script res://tools/validate_popular_recipe_hud.gd
& $godotExe --headless --path . --script res://tools/validate_normal_demo_entry.gd
```

其他回归脚本见 [tools](tools/)，设计说明与开发记录见 [Docs](Docs/)，第三方音频来源与许可见 [音频说明](Audio/README.md)。

临时 BOSS 试玩菜单与外部启动器已移除；独立回归脚本与开发者显式 `-- --test-day=N` 参数保留。

教学回归使用 `validate_tutorial_all_lessons_input.gd` 和 `validate_tutorial_continuity.gd`；旧的 `validate_tutorial.gd` 已清理。详细范围见 [清理记录](Docs/临时试玩入口与旧测试清理_2026-12-18.md)。

当前程序版本为 `0.1.0-playtest.6`，包含梵倪拉与纳芙蒂蒂（临时美术）、技能HUD与订单效果标签、明示难度契约、跨日声望与BOSS逐秒递增扣分，以及闭店留客／最后5秒来客限制、第四日210秒耐心、商人递增购盘与无盘垃圾。主菜单会显示版本号。交付前可运行 `tools/build_release.ps1`，它会执行30套回归、导出、独立启动和哈希检查。具体规则见[开发文档索引](Docs/README.md)。

更新于 2026-12-20。
