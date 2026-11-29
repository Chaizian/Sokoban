# 第三章 · 机关工坊：组合灰盒

2026-11-28当前版本：三关已重绘为revision3自动机关，无stations；完整公共move见证分别29/29/4、11/11/4、32/32/6（动作/移动/推动）。胶面双槽与拆胶一次性、接触弹簧、默认镜头左上高右下低运输趋势，详见chapter03/c03_01～03.md。专项4939/0；GPU完整流程由主Agent记录到verification/automatic-mechanisms.md。下方旧主动胶/弹簧与旧路线仅为历史，真人趣味仍待测。

更新：2026-11-26；状态：精确布局及公共命令见证已落盘，已通过公共规则重放与主线GPU，最终回归记录见verification/glue-chapter03.md；真人教学/趣味待验。关联AC-074～081，延续五章正式范围。

本章当前选3关，每关包含一段完整运输与回收，不按新名词拆成多个短教学。地图保留前两章规则和正交45°/10°视图，高度布局以上方/左方较高、右下分拣较低为趋势。新增灰盒不代表磁力、电路、流体、限回合胶等全部产品机制已经完成。

| 关卡 | 主题 | 主要关系 | 详细布局 |
| --- | --- | --- | --- |
| C03-01 先借挡板，再开捷径 | 先借工具再运走工具 | 弹簧→冰面刹停→回收挡板→传送出口站位 | [逐关设计](chapter03/c03_01.md) |
| C03-02 同船到岸，再分高低 | 连接状态改变可达路线 | 同高组装→整体弹射→单点支撑悬挑→解胶下落→分拣 | [逐关设计](chapter03/c03_02.md) |
| C03-03 先运整体，后走捷径 | 不同阶段采用不同连接状态 | 组合运输→解胶→单箱传送→出口绕行→冰面末端交付 | [逐关设计](chapter03/c03_03.md) |

[完整命令与计数](chapter03/witnesses.json)是可执行参考解，不声明最优或唯一。内置发布前必须逐命令重放、全态撤销和重复重放；定种子1000次动作/撤销覆盖粘合前、粘合后、运输后与解胶后状态。GUI应使用相同见证，从第二章完成进入、章内恢复、逐关结算、第三章章末与重新启动验证。

尚未实测的教学趣味、难度排序、首见机关认知负担保持needs validation，不能用搜索节点数或自动PASS替代真人反馈。当前只做传统位置目标；同步/方向/元素状态目标仍在正式待实现范围。


## 审查修订

独立内容审查曾在C03-01找到32步、货物不经过传送的通关路线，说明初版可跳过预设运输链。已封闭冰面目标上下入口、右侧绕运格及末端目标南入口，先保留38动作绕行解，再用“冰面滑到箱下→攀箱绕上侧”改为30动作参考解；复测记录见verification。C03-02低层目标由[7,3,0]移至[8,3,0]，移出前景高台遮挡，参考解改为27动作。C03-03源侧低层[4,5,-1]留坑，禁止将低箱沿底边直接平推至右下目标；人走台阶桥，箱不能上台阶。未据此宣称穷举所有替代解或最优。

## 2026-11-28 revision2 input migration

Status: verified at Loader / Rules / Session boundaries; GUI and human playtest need validation by main Agent. Scope: AC-074~081 and explicit-controls/contextual-climbing migration contracts.

All three levels use revision=2, append contextual_climbing then explicit_controls after prior capabilities, and define ladders=[] plus explicit stations. No voxel, actor, box, goal, feature or bounds geometry changed. Combination transport / ice / portal / glue themes remain intact.

C03-01 replaces the old empty-space box climb with the existing lower-to-upper corridor: DRRUUUURRRDULLLLLD before spring operation. Spring station is [1,2,0]. C03-02/03 retain their routes, converting old stone climbs to move and mechanism commands to bound operate. Source glue [3,1,1], spring [1,3,1], destination glue [5,1,1]; each is adjacent at equal height to its target. Glue toggles use the same station.

| Level | Actions | Moves | Pushes | Delta from revision1 |
| --- | --- | --- | --- | --- |
| c03_01 | 32 | 31 | 3 | +2 actions/moves; existing corridor replaces empty-space climb |
| c03_02 | 27 | 24 | 2 | unchanged |
| c03_03 | 34 | 31 | 2 | unchanged |

Witnesses contain only move/operate, are found solutions, and do not prove optimality or uniqueness. Historical revision1 fixtures remain owned by main Agent. No claim that legacy preview equals new formal level; legacy preview semantics are retained.

Verification (2026-11-28, Godot 4.7.2.stable.official.ed1daf0bf):

- `D:/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path D:/库洛笔试/库洛推箱子 --script res://tests/test_chapter03.gd -- --skip-fuzz`: exit 0, 294 checks, 0 failures.
- `... --script res://tests/test_chapter03_new_controls.gd`: exit 0, 4014 checks, 0 failures; every witness step legal and nonfailed, final completion/counters, full-state undo and deterministic replay; new capabilities/revision, all direct mechanism/climb bypasses rejected, unknown/off-station operations atomic; seed C03B 1000 valid action/undo checks across prebond/bonded/launched/released banks.
- APPDATA isolated under `D:/库洛笔试/.dev-logs/chapter03-new-controls`; each process bounded by 55s; logs `second.log/.err` and `special.log/.err` in that directory. Error logs empty.
- UI, packed build, service/old identity migrations and human readability are main Agent integration responsibilities; not run in this slice.
