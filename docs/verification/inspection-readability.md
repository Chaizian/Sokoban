# DEMO-INSPECTION-READABILITY

状态：已实现、GPU 专项 verified；更新：2026-11-29。基线 HEAD d82bab5 + 0.3.2-preview 共享工作树。执行者：Codex。未提交/推送；未改动公共规则、资产工厂、编辑器、服务或工具。保护原有未提交修改。

## 行为与文件

- `scripts/ui/board_view_3d.gd`：悬停物体显示 RuntimeState Vector3i.z 高度；箱子分列元素、材质、重量及几何标签；同格目标保留具体标签要求与已归位/不匹配/空位状态，调用公共 GoalRules 判定。特殊地形悬停也显示所处层高。机关说明保留定义驱动的 automatic/explicit/legacy 分支，补地图方向箭头、磁体实际射程、胶面一次性与耗尽状态；传送说明不再暴露 pair_id。保持原屏幕近邻检索，不增加物理查询或逐帧重建。
- `scripts/ui/game_page.gd`：检视卡按真实宽度计算右边距，每次内容变化重置高度，保留原模态/抽屉隔离与覆盖布局。
- `tests/inspection_readability_ui.gd`：真实 Mobile/D3D12 GPU 窗口，通过 Input.parse_input_event 的鼠标移动进入 GUI 悬停链路；逐次比较公共 Rules.fingerprint 全态哈希。13 个正式关初态的箱子和机关，加合法独立复合测试及自动机关演示见证。内部 watchdog 100 秒。

## 实测结果

Windows、Godot 4.7.2.stable.official.ed1daf0bf、NVIDIA RTX 3050 Ti Laptop GPU、Mobile/D3D12。测试进程独立 APPDATA、唯一 user:// 子目录，隐藏启动；外部超时 110 秒。提升权限排除了沙箱证书错误，未购买或重置额度。

| 日志（工作区 `.dev-logs/`） | 退出码 | 实际结果 |
| --- | --- | --- |
| inspection-final-1280.log | 0 | 501 检查 / 0 失败；无 SCRIPT ERROR / ERROR |
| inspection-final-960.log | 0 | 501 检查 / 0 失败；无 SCRIPT ERROR / ERROR |
| inspection-game_shortcut_isolation_ui.log | 0 | 12 / 0；无 ERROR |
| inspection-demo_play_polish_ui.log | 0 | 53 / 0；无 ERROR |

覆盖普通箱、元素金属重量 2 箱、同格圆标签匹配与圆箱占三角目标不匹配；同格目标信息不丢失。公共推箱后目标变空，撤销后恢复匹配，哈希回到原值。另一合法高台用例真实推动箱子从 1 层落到 0 层，悬停读取运行时 0 层，撤销恢复 1 层及完整哈希。自动机关演示通过已有公共命令见证达到胶面耗尽；过程中悬停区分尚可使用与耗尽。

所有悬停检查卡片在棋盘矩形内；规则卡沿用覆盖布局，检查检视前后棋盘矩形一致；暂停覆盖时检视卡不显示。原快捷键及暂停焦点循环专项通过。本次没有用全回归或 headless 启动替代 GPU 体验。

复现命令（在工作区 PowerShell，需保留外部超时）：

```powershell
$env:APPDATA='D:/库洛笔试/.dev-logs/inspection-clean-appdata'
$p=Start-Process 'D:/godot/Godot_v4.7.2-stable_win64_console.exe' -ArgumentList '--path D:/库洛笔试/库洛推箱子 --script res://tests/inspection_readability_ui.gd --log-file D:/库洛笔试/.dev-logs/inspection-final-1280.log' -WindowStyle Hidden -PassThru
if(-not $p.WaitForExit(110000)){ $p.Kill(); throw 'TIMEOUT' }
$p.ExitCode
```

960 档使用独立 APPDATA `inspection-clean-appdata-960`，日志 `inspection-final-960.log`，ArgumentList 最后增加 ` -- --minimum`。回归将脚本替换为 `res://tests/game_shortcut_isolation_ui.gd` / `res://tests/demo_play_polish_ui.gd`，日志替换为表中对应名称，均带 `-- --minimum`，APPDATA 为 `inspection-regression-appdata`。已执行限定文件 `git diff --check`，exit0，仅原工作树 CRLF→LF 提示。

## 图像复核与失败历史

截图位于工程外，不加入游戏源码资产：`.dev-logs/inspection-combined-960.png`、`inspection-combined-1280.png`。已实际打开两图复核：完整检视卡及文字位于画面内；复合箱仍显示目标圆标签要求与已归位状态。正式第四章另有 `inspection-960.png` / `inspection-1280.png`。

首次启动测试未成功落盘，Godot 报 File not found，保留 inspection-direct.log 后续运行记录；首轮 363/0 含根证书 ERROR，不计 clean PASS。提升权限后构造测试先后因能力顺序、磁体数量、锚定与标签守恒失败（inspection-clean-1280 / inspection-green-1280 / green2 / green3），只修正测试数据，未放宽 Loader；合法版本 green4 为 397/0，追加动态高度/一次性见证后最终两档 501/0。失败不计通过。

## 边界与继续入口

needs validation：真人首次理解速度、色觉差异用户反馈、其他 GPU、独立导出版、所有相机角度的遮挡和密集堆叠近邻误选；本次保留原检索，不宣称射线精确命中。没有运行全局导入、全回归或改写已有发布包。无独立审查 Agent，本次为主执行者自查；主 Agent 可按本文件命令重跑集成验证。测试没有注册到共享工具清单，因文件归属限制由主 Agent 决定；同理本记录承载本轮证据，不修改共享 docs/test-plan.md 或 tasks.md。
