# 验证与维护工具

`validate_*.gd` 是独立功能／场景回归，不随正常游戏入口运行。`playtest/` 中是按键游玩回归共用的机器人；文件名含revision或batch不代表已经废弃。

在工程目录运行：

```powershell
$godotExe = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
& $godotExe --headless --path . --script res://tools/audit_resources.gd
& $godotExe --headless --path . --script res://tools/validate_normal_demo_entry.gd
& $godotExe --headless --path . --script res://tools/validate_banquet_and_popular.gd
```

`audit_resources.gd` 实际加载所有美术、音频、场景和着色器，并检查物品目录、动态设施脚本及音频目录，防止清理资源时漏掉格式化路径加载。

## 统一回归入口

Windows成员优先使用不依赖Python的PowerShell入口。它默认运行维护中的24个回归套件，逐项设置超时、保存日志、检查错误并写入`_artifact_work/regressions/report.json`：

```powershell
& .\tools\run_regressions.ps1 -Godot 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
```

只运行指定套件时传入`-Suites`：

```powershell
& .\tools\run_regressions.ps1 -Godot $godotExe -Suites validate_facility_item_inputs,validate_conveyor_routes
```

Python调度器`run_playtest_regressions.py`保留给已经配置Python 3的环境；它与PowerShell入口读取同一份`regression_suites.json`。两个入口都不自动发现历史专项脚本，避免把未纳入维护范围的旧测试误算为正式回归。

使用`-List`（Python为`--list`）查看分类清单。类别为`resources`、`flow`、`orders`、`boss`、`kitchen`、`architecture`、`characters`，专项脚本仍可显式运行。新增默认套件只修改`regression_suites.json`。默认顺序执行，避免教学和按键套件共享输入或配置时互相干扰；Python的`--workers`仅用于已确认可并行的独立套件。

如果Windows自带PowerShell提示禁止运行脚本，可对本次进程执行（不修改全局执行策略）：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_regressions.ps1 -Godot 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
```

失败判定同时检查退出码和日志里的`SCRIPT ERROR:`、`ERROR:`、`FAIL:`、`Assertion failed`；超时、缺失套件也返回非零。已知退出时资源释放警告单独记录，不算功能通过的证据。PowerShell支持Windows PowerShell 5.1及PowerShell 7，报告和日志路径相对于工程目录。

## 默认回归组

`run_playtest_regressions.py` 默认选择已维护的24个资源、开局、订单、宴会、设施、教学、按键、音频、职责边界与梵倪拉角色套件。依赖Python 3，无第三方包：

```powershell
python tools/run_playtest_regressions.py --godot $godotExe
python tools/run_playtest_regressions.py --godot $godotExe --suites validate_conveyor_routes validate_facility_item_inputs
```

默认结果写入Git忽略的`_artifact_work/regressions/`。批量器逐项设置超时、记录退出码，并从日志识别脚本错误和断言失败。Python不可用时可直接运行单个Godot脚本。

其他保留套件用于专项调查；此次清理没有宣称整个历史测试目录全部通过。需要指定天数时使用显式`-- --test-day=N`参数，并将`--log-file`等引擎选项放在`--`之前。保存设置的回归需要允许写入其临时`user://`配置。

## 其他工具

- `generate_demo_audio.py`、`generate_tutorial_music.py`：合成音乐与音效的源生成器，需要NumPy。当前第三方NPC音效使用已转换的WAV，授权来源见`Audio/README.md`。
- `report_dish_balance.gd`、`estimate_daily_income.gd`：读取当前菜品数据的数值检查；估算不等于实际游玩收入。
- `validate_godot.sh`：基础加载检查，可用`GODOT_BIN`指定引擎路径。
- `run_formal_playtest.ps1`：显式运行正式输入游玩测试。
- `build_code_inventory.py`：重建`Docs/当前代码清单/`的正式脚本/场景/工具清单和命名引用行号，使用Python标准库；自动识别已迁移的新文件与仍待处理的旧名称。`Docs/阶段A清单/`保留为历史快照。统计范围见[阶段A映射](../Docs/代码命名映射表_阶段A.md)，迁移结果见[阶段B记录](../Docs/阶段B_正式厨房命名迁移.md)。
- `build_release.ps1`：阶段C本地交付入口，读取维护清单（当前24项），串联Godot Release导出、EXE/PCK独立启动、大小限制、SHA-256和JSON清单。
- `verify_github_zip.ps1`：原仓库main推送后，公开下载对应提交ZIP并校验版本、来源提交、EXE/PCK哈希及独立启动；不上传内容。
- `test_release_pipeline.ps1`：用隔离小型Git夹具检验七类交付判定，含脏源码、构建中改动、跳过与重试，不修改正式运行文件。

构建前后源码必须干净；只有首次完整回归通过才返回0并打印`RELEASE READY`。跳过或重试后通过返回2并标为`unverified`/`unstable`。成功构建在根目录生成`build_manifest.json`与`SHA256SUMS.txt`，和EXE/PCK一并提交。命令及交付提交与源码提交的关系见[工程交付收尾](../Docs/工程交付收尾.md)。

一次性截图、画面原型、旧素材覆盖生成器和已被替代的验收脚本已清理。当前SVG是直接维护的源资源；历史工具可从提交`d31fa35`恢复。
