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

## 默认回归组

`run_playtest_regressions.py` 默认选择已维护的22个资源、开局、订单、宴会、设施、教学、按键与音频套件。依赖Python 3，无第三方包：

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

一次性截图、画面原型、旧素材覆盖生成器和已被替代的验收脚本已清理。当前SVG是直接维护的源资源；历史工具可从提交`d31fa35`恢复。
