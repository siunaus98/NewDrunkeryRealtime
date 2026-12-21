# 阶段C：交付自动化与版本显示

阶段C把当前验证步骤固定成可执行的本地交付流程，并让试玩反馈能够对应到明确版本。它不负责上传 GitHub，也不改变玩法。

本文的`0.1.0-playtest.2`和22项为阶段C验收快照。阶段D沿用同一交付入口，当前版本为`0.1.0-playtest.3`，共享清单共23项；最新运行包及验证见[阶段D记录](阶段D_职责边界与验证.md)。

## 版本号

当前版本在 `project.godot` 的 `application/config/version` 中维护：`0.1.0-playtest.2`。主菜单从同一设置读取并显示版本号，避免文档和程序各写一份版本。

版本记录还包含 Git 短提交号和导出时间。提交号及时间写入交付脚本生成的 `release_manifest.json`，不会写进玩法逻辑。

## 本地交付入口

从仓库根目录执行：

```powershell
& .\NewDrunkeryRealtime\tools\build_release.ps1 `
  -Godot 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
```

脚本按顺序执行：

1. 运行维护中的22项统一回归并保存 JSON 报告。
2. 使用 Godot 原生 `Windows Desktop` Release 预设导出根目录 EXE/PCK。
3. 检查导出日志、文件存在性和 GitHub 普通文件大小限制。
4. 只复制 EXE/PCK 到独立目录，启动原生程序并检查退出码和日志。
5. 生成 `SHA256SUMS.txt` 与 `release_manifest.json`。

交付收尾后默认不重试（`-RegressionRetries 0`）。显式重试通过会标为`unstable`，不算可交付；首次全部通过才可标为`ready`。所有尝试报告保留。

输出位于项目的 `_artifact_work/release/run-*/`，默认被 Git 忽略。`-SkipRegressions`只生成`unverified`结果，返回2，不打印交付成功或发布根目录清单。

如果 Windows PowerShell 禁止本地脚本，使用一次性执行策略：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\NewDrunkeryRealtime\tools\build_release.ps1 `
  -Godot 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
```

构建脚本会在构建前后检查源码干净及HEAD不变，成功后生成根目录`build_manifest.json`与`SHA256SUMS.txt`。先提交源码，再构建、提交四个根目录生成物并推送；然后使用`tools/verify_github_zip.ps1`自动核验原仓库ZIP。完整规则见[工程交付收尾](工程交付收尾.md)。上传仍需显式执行，不隐藏在构建脚本内。

本次阶段C验证结果：版本`0.1.0-playtest.2`，提交`b17a2d9`，22/22回归通过，导出、独立启动和大小检查通过。输出清单位于`_artifact_work/release-stage-c-final/`。

最终根目录文件哈希：

```text
DA288DF88AC2DA8894C964C4D73BF5F716969FE97B239F43BAFEA34599D31341  NewDrunkeryRealtime.exe
CDDD91571AC338B03414F13E18D55F2FA3F3F6687FCCE6D25D5AF1D654551A80  NewDrunkeryRealtime.pck
```

## 已知边界

- 独立启动检查证明程序可以找到 PCK 并创建图形进程，不能代替完整七日人工试玩。
- Godot 退出时资源释放警告单独保留在回归报告，不会被当成功能失败吞掉。
- 程序仍未代码签名，Windows 可能显示未知发布者。
