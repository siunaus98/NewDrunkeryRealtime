# Windows独立运行包

成员从[原GitHub仓库](https://github.com/siunaus98/NewDrunkeryRealtime)点击 **Code → Download ZIP**，完整解压后，双击根目录的 **NewDrunkeryRealtime.exe**。无需安装Godot或单独下载Release附件。

根目录的 **NewDrunkeryRealtime.pck** 必须与EXE放在一起。工程源码位于同包的 `NewDrunkeryRealtime/` 文件夹。旧的 `v0.1.0-playtest.1` Release仍是此前的独立运行包快照；当前分发以仓库main分支的Download ZIP为准。

## Godot内置导出

本项目使用Godot 4.8的原生`Windows Desktop`导出模板。`export_presets.cfg`已纳入版本管理：Windows x86_64、Release、独立PCK、无额外控制台窗口。没有自制启动程序或运行时包装。

资源内嵌的EXE约134 MiB，超过GitHub普通文件100 MiB的上限。使用Godot内置的独立PCK选项后，EXE和PCK各自低于上限，可直接提交到仓库。此处不使用Git LFS，确保GitHub生成的ZIP实际包含可执行文件和资源，而不是下载指针。

1. 打开工程，在`编辑器 → 管理导出模板`中安装与引擎完全匹配的4.8 Stable模板。
2. 选择`项目 → 导出`，使用已有的`Windows Desktop`预设。
3. 点击`导出项目`，输出到仓库根目录的`NewDrunkeryRealtime.exe`，关闭`导出调试`。
4. 将生成的EXE和同名PCK一并提交、推送到main。GitHub会自动将它们包含在该分支的Download ZIP中。

默认输出：仓库根目录`NewDrunkeryRealtime.exe`和`NewDrunkeryRealtime.pck`。使用Steam自包含模式的Godot时，导出器需要能写入引擎`editor_data/temp`临时目录。

命令行同样调用内置导出器：

```powershell
$godotExe = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
& $godotExe --headless --path ./NewDrunkeryRealtime --export-release 'Windows Desktop'
```

等待Godot真正退出并检查导出日志。测试、文档、一次性输出和开发工具通过预设排除；动态加载的正式资源保留。修改游戏后，推送前重新导出并同步EXE和PCK，避免源码与可玩版本不同步。

## 运行范围

阶段D已沿用同一交付入口完成新导出：`0.1.0-playtest.3`，23项完整回归、77项PCK资源检查、134项PCK职责边界检查及独立EXE图形启动均通过。最新大小、源提交与哈希见[阶段D记录](阶段D_职责边界与验证.md)。

阶段B命名迁移后已再次导出并验证：新PCK共72项检查通过，额外覆盖新设施节点、LevelRefs和购买设备；独立EXE/PCK图形启动通过。具体范围及哈希见[阶段B记录](阶段B_正式厨房命名迁移.md)。下方66项是迁移前首次导出的历史验证范围。

本次导出已完成：仅复制根目录EXE与PCK到独立文件夹后，本机Vulkan图形启动与退出检查通过。对新PCK的66项检查通过，覆盖正常标题、第一日100金币、三盘四桶、菜品目录、动态设施与音频，并确认开发测试和文档未混入资源包。

- Windows 64位，默认Forward+。本次在本机NVIDIA Vulkan环境启动验证；尚未在其他组员机器逐一验证。
- 存档与设置使用Godot的`user://`用户数据目录，不要求把工程放在EXE旁边。
- 目前未做代码签名，Windows可能提示未知发布者；从原项目仓库下载并核对来源。
- 本次只提供Windows版本；macOS和Linux需要各自的Godot导出包。
