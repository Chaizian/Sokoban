# V2a：高度动作纵向切片

日期：2026-11-25。状态：核心与GPU回归通过，独立静态审查完成；不代表完整V2或第二章正式内容交付。引擎4.7.2.stable.official.ed1daf0bf，Mobile/D3D12，RTX3050Ti Laptop GPU。

## 已实现

- schema3/rules2增加显式`["voxel_grid", "voxel_height"]`能力；RuleEngine路由到HeightRules纯规则模块。传统能力与第一章hash/行为不变。
- Space＋画面方向攀上一格，支持箱顶/固定高台；检查上移路径和落脚空间。普通方向不会自动踩箱，不能将箱子推上台阶。
- 推出平台后角色/箱子自下而上垂直结算，箱子能落在另一箱顶；带载底箱不可推。被动落下不增加回合。
- 落物砸人、掉出地图下界形成失败事务；失败优先于胜利，局面锁定，覆盖层可Z撤销或重开。完整动作包括落下一次撤销。
- 主菜单“高度玩法演示（不保存进度）”：借低箱登高→推落高箱→绕回地面→回收垫脚箱，8动作/3推见证。演示独立于正式目录与主线恢复槽，已明确标注不保存。
- 保存协议接受climb命令，但必须通过能力、重放、计数和完整状态hash；独立测试目录证明保存恢复与恢复后的撤销。

## 实际检查

命令均使用`D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --log-file D:/库洛笔试/.dev-logs/<记录>.log`。规则/存档加`--headless`，GPU检查保留工程渲染器；所有测试存档使用独立.dev-logs目录。

| 入口 | 结果 |
| --- | --- |
| tools/check_scripts_compile.gd | 28脚本，0损坏 |
| tests/test_height_rules.gd | 1608检查，0失败；含明确失败基线、攀上/路径阻挡、推落/叠箱、砸人/下界、拒绝不改态、全流程撤销、固定种子250115至少1000有效动作/撤销、保存与失败态恢复 |
| tests/height_process_resume.gd -- write / read <相同独立目录> | 两个独立Godot进程均PASS；恢复后可撤销完整推落 |
| tests/height_ui_smoke.gd -- --capture | 实际GPU1280×720，19检查0失败；含四镜头方向攀上及X回退 |
| tests/height_ui_smoke.gd -- --capture --minimum | 实际GPU960×540，19检查0失败 |
| tests/run_all.gd | 1058通过，0失败 |
| tests/test_voxel_core.gd | 22检查，0失败 |
| tests/test_chapter01_voxel.gd | 1014检查，0失败 |
| tests/test_campaign_store.gd | 290检查，0失败 |
| tests/app_smoke.gd | GPU主线55检查，0失败 |
| check_godot_project.py | 56文件，0错/0警告 |
| git diff --check | 无错误 |
| 不含.git/.godot的独立源码副本 | 首次headless --editor --import成功，28脚本0损坏，高度1608检查0失败；副本位置记在工作区.dev-logs/v2a-clean-path.txt |

最初高度用例有11个预期失败；实施后通过。初版GPU测试直接创建App脚本导致根Control尺寸为0，键盘断言虽通过，但截图没有棋盘；已改用正式main.tscn并增加棋盘尺寸断言，重新执行两档窗口通过。不能把该初版画面算作可视验收。

## 画面与首次体验

代理已检查实际GPU截图：[1280×720](../../../.dev-logs/v2a-initial.png)、[960×540](../../../.dev-logs/v2a-initial-min.png)、[失败覆盖层](../../../.dev-logs/v2a-failed.png)。两档可见完整棋盘和关键底栏；右侧长说明可滚动；高台在左上、低箱与目标在前侧。失败弹窗居中，Z可回到安全态；通关主按钮返回主菜单，不写入第一章成绩。无真人试玩、难度或FPS结论。

演示场景保持用户确认的正交45°/水平10°。临时方块美术，不加入新的相机方案。

## 未完成及恢复入口

独立审查：只读审查Agent Kuhn检查HeightRules、能力路由/加载、UI失败/输入、演示路由及climb恢复，未发现明确可复现的HIGH/MED问题。未修改文件或执行测试；运行验证由主Agent完成，审查Agent已关闭。

- V2b：支撑破坏、结构坍塌、喷流/岩浆与遮挡、预览和相应失败恢复。
- 正式第二章逐关布局和体验打磨；本演示为机制验证，不能计作整章设计或关数。
- 体素编辑器完整创作/往返、材质/元素、正式导出与干净源码交付仍未完成。
- 高度演示明确不保存玩家进度；测试证明存储协议可恢复高度动作，不宣称演示已接入产品存档。

源码已落盘；未提交、推送或导出发行包。下次先重查5小时余额，再从V2b单一支撑破坏机制及其可撤销用例开始。
