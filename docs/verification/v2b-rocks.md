# V2b-2：可坠落石块与搭路

更新：2026-11-26。状态：规则及集成验证通过，独立静态审查完成；不是完整第二章或危险系统交付。

目的：明确区分固定地形、任务箱与可坠落石块。破坏下方支撑后，岩石和箱子按离散规则结算，岩石可以形成新踏脚或堵住路线。固定世界不自动下落，不模拟结构应力。

契约：能力链增加falling_rocks，仅该能力允许rocks数组（1～64个id/map_id/position记录）；运行态rocks以ID保存三维位置。岩石不可推、不可炸，不参与目标箱计数；有实体体积并可提供支撑，和箱子/角色一起自下而上结算。初态须稳固、无重叠；整事务撤销和命令重放恢复。

主Agent负责视图、菜单、演示数据与集成验证；规则Agent Cicero负责core文件和test_falling_rocks.gd。不得相互覆盖文件。源码不提交或推送。

演示“落石搭路”：炸墙R→攀上R→移动R，共3动作/1推。岩石原先太高，破坏支撑后落为踏脚，取得岛上推箱站位。主菜单入口明确不保存主线进度。岩石用蓝灰方块与顶面凸条区分于木箱、固定地形和橙色支撑。

## 实测记录

Godot 4.7.2.stable.official.ed1daf0bf；Mobile/D3D12，RTX3050Ti Laptop GPU。测试用独立.dev-logs目录，不覆盖玩家存档。规则命令以`D:/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path D:/库洛笔试/库洛推箱子 --log-file D:/库洛笔试/.dev-logs/v2b2-<记录>.log -s res://tests/<入口>.gd`执行，GPU去掉--headless。

| 入口 | 结果 |
| --- | --- |
| tests/test_falling_rocks.gd | 31检查0失败；已红→绿。包含叠放落石、箱/石支撑、实心阻挡、失界/砸人及撤销、非法初态和旧能力隔离；主Agent复核绿灯 |
| tests/rocks_ui_smoke.gd -- --capture | 实际GPU1280×720，18检查0失败 |
| 同上加--minimum | 实际GPU960×540，18检查0失败 |
| tests/rocks_process_resume.gd -- write/read 独立目录 | 两个独立进程PASS，恢复后撤销的完整hash与初态一致 |
| tests/test_height_rules.gd | 1608/0（规则Agent执行） |
| tests/test_collapse_rules.gd | 33/0（规则Agent执行） |
| tests/test_voxel_core.gd | 22/0（规则Agent执行） |
| tests/test_campaign_store.gd | 290/0 |
| tests/test_chapter01_voxel.gd | 1014/0 |
| tests/app_smoke.gd | 原三关实际GPU55/0 |
| tools/check_scripts_compile.gd | 34脚本0损坏 |
| 资源引用检查 | 66文件0错误/0警告 |
| git diff --check | 无错误 |

主Agent检查实际小窗口落石截图，岩石凸条、箱子、目标、侧栏与底栏可见。两档键盘见证可完成；额外确认岩石节点复用并跟随权威坐标，落石不能推动，预览锁定棋盘，取消不消费，演示不写主线成绩。无真人试玩或FPS结论；本轮未做正式导出与新的干净副本。

后续仍需撞击破坏、危险/遮挡、编辑器创作、正式第二章、真人试玩与导出验证。

独立审查Agent Pauli只读核对实体互斥、初态支撑、实心阻挡、统一重力、失败分支、全态hash与视图读取；未发现可复现HIGH/MED。未独立运行测试，已关闭。未提交/推送。
