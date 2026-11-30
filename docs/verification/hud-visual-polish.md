# HUD 视觉层级切片

状态：已实现，图形专项验证完成；更新：2026-11-30。基线：0.5.4-preview、HEAD d82bab5 的已有未提交工作树。执行者：Codex；无子 Agent、无 Git 提交。

范围：用户指定的可见 HUD 小切片，对应产品 HUD/分辨率适配要求。未分配新 AC 编号，未变更规则、存档、输入契约或公共主题。仅修改 scripts/ui/game_page.gd，新增 tests/hud_visual_polish_ui.gd 与本记录；遵守文件归属限制，未修改 tasks/test-plan/发布文件。

## 实现

- 章节与标题放入紧凑深蓝头部，暖金统计使用独立嵌入区。
- 薄荷色目标进度使用独立徽标，与教学短句保持同一固定高度行。
- 状态提示与操作按钮放入独立底栏；局部缩减装饰留白，保持棋盘空间。
- 底栏重复快捷说明单行省略，完整内容保留在悬停提示及操作抽屉。关键操作按钮不省略，所有原命令及键位保持。
- 装饰 Panel 忽略鼠标；原有按钮焦点和弹层隔离逻辑保持。

## verified：执行与证据

Windows、Godot 4.7.2.stable.official.ed1daf0bf、Mobile/D3D12、NVIDIA GeForce RTX 3050 Ti Laptop GPU。APPDATA 隔离至 D:/库洛笔试/.dev-logs/hud-appdata。通过 Python subprocess.run(capture_output=True, timeout=65) 启动，每个测试另有 55/60 秒内部退出条件。

命令模板（PowerShell，工作目录 D:/库洛笔试/库洛推箱子）：

```powershell
$env:APPDATA='D:/库洛笔试/.dev-logs/hud-appdata'
& D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --script res://tests/hud_visual_polish_ui.gd -- --minimum
```

去掉 `-- --minimum` 为 1280×720。其余入口用同样参数替换脚本名，均实际启动 GPU 窗口，不使用 headless 代替画面验收。

| 入口 | 960×540 | 1280×720 |
| --- | --- | --- |
| hud_visual_polish_ui | exit 0，96 检查/0 失败 | exit 0，96/0 |
| clarity_ui | exit 0，96/0 | exit 0，96/0 |
| demo_play_polish_ui | exit 0，53/0 | exit 0，53/0 |
| player_guidance_ui | exit 0，211/0 | exit 0，211/0 |

新测试覆盖第一/四章的教学、普通、暂停、结算控件边界，标题与统计不重叠，目标位于棋盘上方，底栏位于棋盘下方，教学显隐/首步后棋盘矩形相同，暂停隔离移动。结算专项截图由直接打开结算弹层取得，仅证明布局；真实结算交互由现有 demo_play_polish_ui 覆盖。

主 Agent 复核后追加：规则卡关闭按钮改为 14 字号、上下 padding 3，允许焦点导航和 Enter 激活。未修改 Guide 文案。两尺寸新增短正文无需滚动、长正文仍可滚、长正文不改变棋盘及键盘关闭断言；960 第四章截图确认四行正文无滚动条。旧 Harness 仅填 physical_keycode 的合成 Enter 未触发 Godot 默认 ui_accept，曾出现 2 条测试失败；专项现同时填写 keycode/physical_keycode，最终通过，生产输入映射未改。现有教学专项在紧凑按钮后复跑最低窗口 211/0；其他已有专项结果在此小修前取得。

实测棋盘：960×540 下为 928×310，与任务给定旧尺寸相同；1280×720 下为 1248×490。两个关卡及规则卡显隐/首步均稳定。

日志目录：D:/库洛笔试/.dev-logs/；文件名 `hud-{入口}-min.log` 与 `hud-{入口}-720.log`。所有最终日志均出现 `ERROR: Failed to read the root certificate store.`（os_windows.cpp:2582），退出码仍为 0；不宣称日志完全无 ERROR。无 SCRIPT ERROR 或 HUD 断言失败。首次未同步逻辑画布的测试失败保存在 hud-min.log/hud-min.err，修正的是测试窗口 content_scale_size，未以缩放 UI 解决问题。

截图目录：D:/库洛笔试/.dev-logs/hud-visual-polish/；命名 `{c01_01|c04_03}_{teaching|normal|pause|completed}_{960|1280}.png`。已用 view_image 复核两尺寸代表图，头部、目标、按钮及弹窗无关键裁切；对照任务提供的 clarity_before_c01_01_960.png / clarity_before_c04_03_960.png。画面中棋盘材质来自并行工作树，不归因于本切片。

## needs validation：边界

未进行独立导出、干净检出、全套规则测试、真人首次体验或外机测试；本切片不据此宣称产品完成。未新增保存失败故障注入。所有已有 dirty 修改保留；本次增量以 .dev-logs/hud_game_page_before.gd 快照比对审查，只有局部布局/样式及快捷说明 tooltip 的差异。
