# DEMO-POLISH-PLAY 游玩弹窗打磨

状态：已实现，专项 verified；整合/导出/真人体验 needs validation。日期：2026-11-29。
基线：HEAD d82bab5 + 已存在 UIv2 共享工作树；非冻结构建。关联：项目6.1暂停/重开/结算、6.3窗口与输入；原AC映射沿用 player-ui-v2.md，不新增玩法需求。

## 范围与结果

只修改 scripts/ui/game_page.gd，新增 tests/demo_play_polish_ui.gd 和本文。保留接手时该页的UIv2教学覆盖卡、固定目标行及既有文案修改；未修改规则、关卡、存档、工具、主题或3D视图，未提交/推送。

发现并修复：弹窗按钮此前FOCUS_NONE，输入层吞Tab且Enter固定执行主行动，键盘无法选择取消/返回。现在打开聚焦主行动，Tab/Shift+Tab、方向键在可见按钮间循环，Enter/空格激活焦点；交互选择弹窗保留方向选格，E仍是原主行动快捷键。关闭释放弹层焦点，恢复棋盘输入；底层主内容递归禁用鼠标和焦点。原Esc、Z、X、R快捷键保留。

弹窗增加小号类别、明确标题/正文、等宽行动按钮，下方以分隔线区分离开入口；没有导航时不显示空分隔线。保留“继续作业”“重开本关”“确认重开”“取消 Esc”“返回作业”“再看一条”“下一关”等既定按钮文字。暂停和重开正文缩短；R→Enter确认重开保持兼容。曾试验取消默认焦点，发现height/jets既有测试契约后撤回，最终版本没有改变该快捷操作。

## 实测命令与证据

执行者：Codex代理；Windows / Godot 4.7.2.stable.official.ed1daf0bf / Mobile D3D12 / NVIDIA RTX3050Ti Laptop GPU。
所有下列命令引擎前先为子进程设置独立 APPDATA（工作区 .dev-logs/demo-play-polish-data-*），新专项额外为App配置唯一user://demo_play_polish_PID_TICKS目录；不读取或覆盖真实玩家存档。

```powershell
$env:APPDATA='D:/库洛笔试/.dev-logs/demo-play-polish-data-final960'
& D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --script res://tests/demo_play_polish_ui.gd --log-file D:/库洛笔试/.dev-logs/demo-play-polish/final-960.log -- --minimum
# 默认尺寸同命令，APPDATA后缀改final1280，log-file改final-1280.log，去掉 -- --minimum。
# 现有专项：同引擎/工程，分别改 --script 与 --log-file，APPDATA独立。
# tests/app_smoke.gd -> app-smoke.log
# tests/height_ui_smoke.gd -> height-ui.log
# tests/player_guidance_ui.gd -> guidance-ui.log，追加 -- --minimum
```

| 实际入口 | 退出码与结果 |
| --- | --- |
| 新专项 960×540 | exit0，53 checks / 0 failures，55秒内部超时 |
| 新专项 1280×720 | exit0，53 checks / 0 failures，55秒内部超时 |
| app_smoke | exit0，56 checks / 0 failed；最终恢复重开默认焦点前运行，焦点兼容恢复后由高度专项与新专项覆盖 |
| height_ui_smoke | exit0，19 checks / 0 failures |
| player_guidance_ui --minimum | exit0，211 checks / 0 failures |
| git diff --check -- scripts/ui/game_page.gd | exit0，仅既有CRLF归一化提示 |

专项从真实App入口创建第一关，经合成InputEventKey移动、Esc暂停、Tab选择重开、取消返回暂停、连续循环焦点、输入屏蔽、H提示、鼠标下一条、Esc返回、R取消和R→Enter重开，再用solver-report中的正式解法经真实移动键通关，键盘选择返回选关并Esc回主菜单。断言完整状态指纹、棋盘矩形、窗口内按钮/卡片边界。鼠标使用InputEventMouseButton坐标命中，验证遮罩阻挡底层帮助按钮，非pressed信号替代。未把这些事件当真人操作记录。

首次red确实复现无焦点/无法Tab选择/Enter执行错误按钮；首次脚本还错误假定定义含solution，随后改用现有solver-report.json。最终日志无SCRIPT ERROR，但均含引擎ERROR: Failed to read the root certificate store（platform/windows/os_windows.cpp:2582），不能称日志完全无ERROR；未修改工具或证书配置。所有测试进程已退出。

截图共8张，位于工作区工程外 `.dev-logs/demo-play-polish/`：pause、restart、hint、completed各有-960.png和-1280.png。已目视检查两种尺寸的布局及最终restart-960/completed-1280；卡片与按钮无裁切，教学卡开关及弹层往返不改变棋盘矩形。

## 交接与未测

- **需主Agent复核**：截图棋盘只见底座，角色/箱子未显现；规则状态与真实命令通关测试正常。board_view_3d/voxel_asset_factory归另一Agent，未改动、未定位，不将本截图作为棋盘美术通过证据。
- 未跑全局import、全回归、独立导出、干净检出；未测所有后续章节长预览正文、所有缩放/DPI、错误加载弹窗、真人首次理解与主观体验。新焦点行为在其他弹窗上的整合回归由主Agent安排。
- 无新公共接口/协议变化。主Agent合并本记录到docs/tasks.md/test-plan.md并登记新专项；这些共享文档不在本任务文件归属内。

## 最终集成追加：提升权限 clean 回归

主Agent同步导航/音量/编辑器及视觉Agent交付后，在当前共享工作树再次实际运行。命令沿用上文，仅执行权限为require_escalated，APPDATA使用 `.dev-logs/demo-play-polish-data-elevated{960,1280,-guidance,-height,-app}`，日志分别为 `.dev-logs/demo-play-polish/elevated-{960,1280,guidance,height,app}.log`。高度入口附 `--quit-after 3600`，其他入口沿用脚本55/90秒超时。未改工具/配置。

最终结果：960专项53/0、1280专项53/0、最低窗口教学211/0、高度UI19/0、App流程56/0，所有进程exit0。Select-String检查上述elevated日志，`SCRIPT ERROR|ERROR:`零匹配；先前沙箱证书ERROR记录保留，不计clean PASS。

截图最终共10张：上述8张由提升权限的最终专项重写，另有 `play-960.png` / `play-1280.png`。新专项在截取前等待0.3秒并等待frame_post_draw，初态截图确认人物、三箱与目标可见。此前“只见底座”交接疑虑现已澄清：居中暂停/结算卡覆盖了实体所在中心区域，初态和教学截图显示实体正常；不再把它列作已知渲染缺陷。

目视检查当前集成HUD：960游玩棋盘矩形约(16,124)-(944,436)，高度312；右上规则卡约(584,118)-(936,300)，在窗口内、覆盖棋盘、不占主列尺寸，长正文有滚动条；完整规则仍可重看。教学211项验证既有规则卡/开关/移动/撤销及拒绝刷新保持棋盘矩形。中央弹窗卡约592逻辑像素宽，暂停/结算上下两组按钮均在540高窗口内；1280截图亦已目视确认。保留现有卡片覆盖方式，不借本切片调整BoardView取景或教学卡位置。

最终仅三份归属文件变更；diff --check通过。全局导入/全回归/导出/干净检出/所有后续预览及真人体验仍为needs validation，交由主Agent整合验收。未提交推送。
