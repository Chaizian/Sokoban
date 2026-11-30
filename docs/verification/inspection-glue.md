# INSPECT-GLUE

状态：已实现、专项 verified；2026-11-29。基线：0.4.0 未提交共享工作树。执行者：Codex。关联：INSPECT-GLUE（只读悬停与最低窗口验收）；不新增规则或 eligibility 判定。

## 实际增量

- `scripts/ui/board_view_3d.gd` inspection 部分：箱体描述追加 `_glue_inspection`，从 `_last_state.glue_groups` 找到包含本箱的成员组，以 `_last_definition.boxes` 的真实 weight（缺省1）求和；显示箱数、总重量。anchor 非空显示“固定胶面”；仅存在 turns_left 时显示“剩余 N 个有效动作回合”。无组不显示组合信息。
- 脚下地形改用短摘要，保留“脚下是冻面”等原检查锚点；独立地形悬停的完整描述保留。
- 新增 `tests/inspection_glue_ui.gd`；没有修改 game_page、registry、core、data 或既有测试。board 文件开工前已有大量未提交改动，Git 对 HEAD 的整体 diff 不等于本切片增量；本切片仅增加组合 helper、一次调用和一行地形摘要替换。

## verified

精确引擎 `D:/godot/Godot_v4.7.2-stable_win64_console.exe --version`：退出0，`4.7.2.stable.official.ed1daf0bf`。

Windows / Mobile D3D12 / NVIDIA GeForce RTX3050Ti Laptop GPU，实际图形进程，960×540。专测使用已有 `test_glue_rules.gd::fixture()` 的合法定义，增加 weighted_boxes、水/冰能力、重量2箱、同格目标及冻面，game_page 正常加载验证。组合全部通过该页面的公共 Session.perform(glue R) 生成，没有修改 RuntimeState；移动 D、R 推进有效动作，Session.undo 恢复完整指纹。

三种场景：限时两箱（总重量3）、永久两箱（无 turns_left）、限时单箱固定胶。覆盖初始未胶合→胶合→2回合→1回合→过期，以及逐步 undo 到初始；永久组合经过移动仍不显示倒计时。通过 `Input.parse_input_event(InputEventMouseMotion)` 真实 GUI hover，验证两成员、目标/脚下摘要、卡片在棋盘内、正文完整位于卡片内、每次 hover 的完整状态指纹和定义不变。结果 **130 checks / 0 failures**。

运行命令（sandbox 与提权复跑命令相同，仅 APPDATA 与日志名前缀不同）：

```powershell
$env:APPDATA='D:/库洛笔试/.dev-checks/inspect-glue-clean-appdata'
New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
$p=Start-Process D:/godot/Godot_v4.7.2-stable_win64_console.exe -ArgumentList '--path D:/库洛笔试/库洛推箱子 --script res://tests/inspection_glue_ui.gd' -WindowStyle Hidden -PassThru -RedirectStandardOutput D:/库洛笔试/.dev-checks/inspect-glue-clean.out.log -RedirectStandardError D:/库洛笔试/.dev-checks/inspect-glue-clean.err.log
if (-not $p.WaitForExit(70000)) { $p.Kill(); 'TIMEOUT' } else { "EXIT=$($p.ExitCode)" }
```

测试内部另有60秒退出计时器。首次 sandbox：退出0、130/0，但 stderr 有 `ERROR: Failed to read the root certificate store.`，不作为 clean log。原始日志 `.dev-checks/inspect-glue.{out,err}.log`。提权复跑：退出0、130/0，stderr 空，无 SCRIPT ERROR/ERROR；日志 `.dev-checks/inspect-glue-clean.{out,err}.log`。两次独立 APPDATA，不接触真实玩家存档。首次超长 shell 写入/启动调用自身退出-1且文件未落盘，随后使用 apply_patch 写入并成功运行；不算游戏测试失败或通过。

## needs validation / 交接

没有全局 import / format / 完整回归，没有修改或重跑主 Agent 正在运行的131入口回归，也没有提交推送。该新测试尚未注册（registry 归主 Agent）。未进行独立导出、其他窗口尺寸/系统缩放、人工视觉质量试玩或所有元素/标签组合穷举；本专项的完整可见结论限于上述960×540实际图形布局检查，不宣称产品完成。最低窗口无需 game_page 调整。

恢复入口：主 Agent 检查本页列明的三个 owned files，按上述命令复跑专项；如需集成 registry / 总验收历史，由主 Agent 写入持有文件。
