# NewDrunkeryRealtime

沙漠题材的实时料理经营与战斗肉鸽游戏。当前包含七日经营、菜单规划与每日热门菜品、BOSS 群体宴会、角色与祝福成长、设施专属强化、教学模式及游戏内测试入口。

完整的玩法介绍、默认操作、目录与许可说明见 [仓库首页 README](../README.md)。合作玩法是设计方向，当前主要验证单人流程和交互体验。

## 引擎与启动

使用 **Godot 4.8 Stable（Steam）**；当前本机版本为 `4.8.stable.steam.6b1d9928d`。默认采用 **Forward+** 渲染。

1. 在 Godot 项目管理器中导入本目录的 `project.godot`，等待资源导入完成。
2. 按 **F5** 运行项目，从主菜单选择“开始”或“教学模式”。
3. 如需直接体验宴会，在主菜单选择“BOSS测试”，再选择第四日或第七日。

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
& $godotExe --headless --path . --script res://tools/validate_boss_playtest_panel.gd
```

其他回归脚本见 [tools](tools/)，设计说明与开发记录见 [Docs](Docs/)，第三方音频来源与许可见 [音频说明](Audio/README.md)。

更新于 2026-12-15。
