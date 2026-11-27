# V2b-3：定向喷流与高度遮挡

更新：2026-11-26。状态：规则与集成通过，独立静态审查完成；不代表完整危险/流体系统或正式第二章完成。

目标：定向喷流只在其高度传播；遇固定体素、可破坏支撑、箱子或岩石停止。移走挡板后在本动作结算中立即刷新危险；失败优先于胜利，整事务撤销与重放恢复。

能力链在falling_rocks后追加hazard_jets，必填hazards数组1～16个`{id,map_id,position,direction,range}`。direction为UDLR、range为1～24；来源锚定于固定stone/wall体素，来源本格不危险，喷口不能作为攀爬支撑。初始角色触险拒绝加载。危险场为只读派生查询，不进RuntimeState；规则语义参与新能力的内容hash，旧能力保持原样。

主Agent负责演示数据、危险显示、Alt＋方向动作预览与GPU/恢复验证；规则Agent Pascal负责core及test_hazard_jets.gd。喷口用黄色箭头，危险格用红色十字；耐热箱挡流但不受伤。Alt＋方向只读预演动作后的危险范围，Enter执行、Esc取消；普通方向仍可直接行动，失败后Z撤销。炸墙预览也使用结算后的危险场。

演示“保留挡板”：LDD R（即LDDR）完成两箱归位，4动作/2推动；失败分支DLU使挡板离开射线，玩家触险。演示不写主线恢复槽或成绩。不是正式关卡数量/难度验收。

## 实测

Godot 4.7.2.stable.official.ed1daf0bf，工程Mobile/D3D12，GPU RTX3050Ti Laptop GPU。命令使用实际引擎完整路径，`--path D:/库洛笔试/库洛推箱子 --log-file D:/库洛笔试/.dev-logs/v2b3-<记录>.log -s res://tests/<入口>.gd`；规则加--headless，GPU保留工程渲染器。测试存档均在独立.dev-logs目录。

| 入口 | 结果 |
| --- | --- |
| test_hazard_jets.gd | 61检查0失败，规则Agent红→绿；主Agent复核绿灯 |
| jets_ui_smoke.gd -- --capture | GPU1280×720，11检查0失败 |
| 同上加--minimum | GPU960×540，11检查0失败 |
| jets_process_resume.gd -- write/read 独立目录 | 两个独立进程PASS；失败态重放与撤销回安全态hash一致 |
| test_campaign_store.gd | 290/0 |
| app_smoke.gd | 最终GPU56/0，含显式失焦暂停验证 |
| 规则Agent回归 | 落石31/0、高度1608/0、坍塌33/0、第一章逐命令1014/0 |
| 全脚本检查 | 38脚本0损坏 |
| 资源引用检查 | 70文件0错误/0警告 |
| git diff --check | 无错误 |

首次GPU旧流程检查曾失败：诊断显示窗口失焦后modal=pause、focus=false，模拟方向键被正常暂停层拦住。测试现以unfocusable窗口运行合成输入，另外显式触发生产页_on_focus_exited验证暂停；生产失焦保护未关闭，最终56/0。原失败日志保留在v2b3-app.log/app-recheck.log，不算通过证据。

主Agent检查实际GPU初态与预览截图。预览显示完整动作后局面及危险场，避免旧位置挡板遮住未来危险格；取消恢复实时局面，session/hash/历史不变，确认只执行一次。喷流演示货箱用蓝灰涂层表示耐热，仍为临时美术。喷口与红色十字在两档棋盘均可见；侧栏长说明可滚动。无真人试玩、导出或性能结论。

范围外：岩浆地面、液体模拟、计时危险、弹簧/粘胶/元素、撞击破坏及完整编辑器；继续按切片实施。

独立审查Agent Kierkegaard只读核对本切片与危险设计约束，未发现可复现HIGH/MED；未修改文件或复跑测试，已关闭。源码未提交/推送。收尾账户查询再次失败，当前余额未知；用户最后报告为66%，不把历史值当实时额度。
