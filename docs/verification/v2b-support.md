# V2b-1：可破坏支撑与箱子失撑

更新：2026-11-26。状态：规则与集成验证通过，独立静态审查完成；不是完整V2b或正式第二章交付。

目标：显式炸墙移除标记支撑→箱子垂直落下→继续运输→归位；同一撤销恢复支撑、库存、箱子和计数。固定地形不自动坍塌，尚不支持可坠落石块结构、喷流、岩浆或元素。

主Agent拥有UI、显示、演示数据、存档命令白名单与集成检查；规则Agent Herschel拥有core规则/加载/查询/哈希与tests/test_collapse_rules.gd。共享目录按文件划分，不提交/推送。

## 数据与操作

- 能力精确为`["voxel_grid", "voxel_height", "voxel_collapse"]`，新增`breakable`体素，边框仍须固定。
- 命令`{"type":"wall_bomb","direction":"R"}`，角色同高正交相邻格为中心；中心必须可破坏。仅移除中心及同高四邻格内的breakable，不伤其他对象；遵循mechanics-expansion.md EX-003。
- 初始炸墙道具0～9，运行库存由状态保存。成功炸墙只加action/item_use，不加move/push；非法命令无消费。传统关与高度关不因此改变规则或已有内容身份。
- Shift＋方向打开预览。通过公共纯规则试算获得实际移除集合，显示顶部边框和是否出现失败；Enter执行、Esc取消。预览不改会话、历史、库存或成绩。
- 主菜单支撑破坏演示不保存主线进度。演示见证为炸墙R→移动R→移动R，3动作/2推动，测试用例以实测为准。

## 验证记录

实测引擎4.7.2.stable.official.ed1daf0bf，工程Mobile/D3D12，GPU为RTX3050Ti Laptop GPU。所有测试存档使用工作区.dev-logs独立目录，不触碰玩家进度。

| 入口 | 已执行结果 |
| --- | --- |
| tests/test_collapse_rules.gd | 红灯25检查7预期失败；绿灯33检查0失败（规则Agent执行，主Agent复核绿灯） |
| tests/collapse_ui_smoke.gd -- --capture | 实际GPU1280×720，15检查0失败 |
| 同上加 --minimum | 实际GPU960×540，15检查0失败 |
| tests/collapse_process_resume.gd -- write/read 独立目录 | 两个独立进程PASS，恢复后撤销可还原支撑和高箱 |
| tests/test_height_rules.gd | 1608检查0失败 |
| tests/test_campaign_store.gd | 290检查0失败 |
| tests/test_chapter01_voxel.gd | 1014检查0失败（规则Agent执行） |
| tests/test_voxel_core.gd | 22检查0失败（规则Agent执行） |
| tests/app_smoke.gd | 第一章实际GPU55检查0失败 |
| 资源引用检查 | 62文件0错/0警告（添加跨进程脚本前） |
| git diff --check | 无错误 |

运行命令使用`D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --log-file D:/库洛笔试/.dev-logs/v2b-<记录>.log -s res://tests/<入口>.gd`；规则/进程检查另加--headless。GPU截图已检查：预览确认移至右侧，避免遮住箱子与落点；两档窗口均可见棋盘和确认按钮。无真人试玩、正式导出或性能结论。

最终UI状态提示文字调整后已复测实际GPU15/0，31脚本0损坏。初次GPU预览弹窗居中遮挡落点，已修正并在两档窗口复测。独立审查Agent Darwin只读检查指定代码与EX-003/坍塌约束，未发现可确认、可复现HIGH/MED，未运行测试；审查Agent已关闭。未提交或推送。

## 后续

可坠落石块及动态体素占用/支撑、连锁坍塌、危险传播与遮挡、失败预览、跨进程恢复、编辑器创作及正式第二章仍需逐切片实施。当前简单演示不是正式关卡数量或难度验收。
