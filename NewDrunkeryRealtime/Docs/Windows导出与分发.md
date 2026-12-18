# Windows独立运行包

成员无需安装Godot。**[直接下载Windows 64位试玩包](https://github.com/siunaus98/NewDrunkeryRealtime/releases/download/v0.1.0-playtest.1/NewDrunkeryRealtime-Windows-x86_64.zip)**，完整解压后双击其中的EXE。备用入口：[本次试玩发布页](https://github.com/siunaus98/NewDrunkeryRealtime/releases/tag/v0.1.0-playtest.1)，展开Assets后点击`NewDrunkeryRealtime-Windows-x86_64.zip`。

当前版本标记为预发布版。分享时使用上述指定标签的页面或附件地址，避免使用`releases/latest/download/…`；当前试玩包的该通用下载路径返回404。若GitHub网页附件列表未加载，可使用直接下载链接。

仓库的`Code → Download ZIP`以及Release底部的`Source code (zip)`均为源码包，供开发使用。可玩包在Release的Assets中单独提供。

## Godot内置导出

本项目使用Godot 4.8的原生`Windows Desktop`导出模板。`export_presets.cfg`已纳入版本管理：Windows x86_64、Release、资源内嵌单EXE、无额外控制台窗口。Godot原生导出器直接生成ZIP；没有自制启动程序或运行时包装。

1. 打开工程，在`编辑器 → 管理导出模板`中安装与引擎完全匹配的4.8 Stable模板。
2. 选择`项目 → 导出`，使用已有的`Windows Desktop`预设。
3. 点击`导出项目`，选择ZIP路径，关闭`导出调试`。
4. 上传ZIP到GitHub Release的Assets。EXE不提交到源码目录，GitHub源码包继续保持精简。

默认输出：仓库根目录`builds/windows/NewDrunkeryRealtime-Windows-x86_64.zip`。首次导出前创建对应目录。使用Steam自包含模式的Godot时，导出器需要能写入引擎`editor_data/temp`临时目录。

命令行同样调用内置导出器：

```powershell
$godotExe = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
New-Item -ItemType Directory -Force builds/windows | Out-Null
& $godotExe --headless --path ./NewDrunkeryRealtime --export-release 'Windows Desktop'
```

等待Godot真正退出并检查导出日志。测试、文档、一次性输出和开发工具通过预设排除；动态加载的正式资源保留。

## 运行范围

本次导出已完成：ZIP解压后的EXE直接启动与退出检查通过；图形模式在本机Vulkan环境启动通过。对同一EXE内嵌资源包的66项检查通过，覆盖正常标题、第一日100金币、三盘四桶、菜品目录、动态设施与音频，并确认开发测试和文档未混入运行包。

- Windows 64位，默认Forward+。本次在本机NVIDIA Vulkan环境启动验证；尚未在其他组员机器逐一验证。
- 存档与设置使用Godot的`user://`用户数据目录，不要求把工程放在EXE旁边。
- 目前未做代码签名，Windows可能提示未知发布者；从项目Release下载并核对发布来源。
- 本次只提供Windows版本；macOS和Linux需要各自的Godot导出包。
