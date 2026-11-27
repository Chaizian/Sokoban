# V0/V1：体素空间重构与第一章3D演示验证

日期：2026-11-25。执行者：主Agent＋两项实现子Agent＋独立只读审查Agent。构建：当前工作区源码，未提交；非独立导出包。范围为用户授权的3D体素地图/场景与第一章三关演示，不包含V2高度动作或完整产品验收。

## 已交付

- CellSpace统一[x,y,h]与Godot世界轴；VoxelWorld查询固定体素、动态覆盖、占位和上下支撑，派生缓存不进入历史。
- schema3/rules_version2原生三关，旧schema2严格校验后单向导入同一运行时；未支持能力明确拒绝。
- RuleEngine使用三维位置、支撑与体积阻挡；全态hash、前态快照和关键动作分类保持纯规则。
- GridMap/MeshLibrary固定地形、独立箱子/角色/目标、SubViewport和正交相机；可90°旋转、俯视、复位及完整墙体/剖切切换。
- C01-01站到另一边、C01-02先让一步、C01-03先看终点接入菜单/选关/解锁/结算/章末、本地保存恢复与三级提示。
- Resume3、Profile2、Settings1独立版本；旧Resume2覆盖前保留原字节，未来主档/备份拒绝覆盖，写失败仍保留脏快照。

## 运行环境

Godot4.7.2.stable.official.ed1daf0bf，Mobile / D3D12，NVIDIA GeForce RTX3050Ti Laptop GPU；主窗口1280×720和960×540。素材为代码生成几何，中文仍为系统字体回退。未测其他GPU、导出模板或稳定FPS/内存目标。

最终检查以工作区日志路径运行，并允许Godot正常读取系统资源。早期子Agent受沙箱限制产生系统证书/缓存访问错误，不作为最终无错误证据；主Agent的最终规则、服务、视图、GPU和干净副本日志均另行复核。

## 自动与实际GPU证据

| 检查 | 实际结果 |
| --- | --- |
| tests/run_all.gd | 1058 passed / 0 failed；旧基础样例、随机撤销、规则与历史 |
| tests/test_voxel_core.gd | 22 checks / 0 failures；坐标/高度/支撑/覆盖/hash/非法定义 |
| tests/test_chapter01_voxel.gd | 1014 checks / 0 failures；原生/导入两路径逐步与独立二维oracle对照 |
| tests/test_campaign_store.gd | 290 checks / 0 failures；成绩、三关、恢复、故障、备份、旧档与未来保护 |
| tests/ui_smoke.gd | 0 failures；实际GamePage键盘、暂停、取消重开、胜利撤销与重开 |
| tests/voxel_view_smoke.gd | 0 failures；资源/节点复用、状态只读、映射/取景、覆盖/切图、墙体模式 |
| tests/app_smoke.gd，GPU1280×720 | 47 checks / 0 failed |
| 同上，GPU960×540 | 47 checks / 0 failed |
| tests/process_resume.gd，write/read两个独立进程 | PASS / PASS，恢复Vector3i与撤销 |
| tools/check_scripts_compile.gd | 22 scripts / 0 broken |
| 场景资源路径检查器 | 40 files，0 errors / 0 warnings |

第一章固定oracle来自MIT level-design的独立MoveModel.step，保存为tests/fixtures/chapter01_oracle.json；测试执行不依赖该Skill。逐命令比较位置、箱子集合、胜利时点与计数，并验证全撤销/再次重放，避免“同一步数但规则已变”。

| 关卡 | 有效移动 | 推动 | 状态等价 |
| --- | --- | --- | --- |
| C01-01 | 17 | 9 | 通过 |
| C01-02 | 53 | 25 | 通过 |
| C01-03 | 41 | 20 | 通过 |

这些是既有见证的复现，不把检查计数相加当成需求完成率，也不宣称步数代表难度/趣味或全局最少移动。

## 首次体验路径

由Agent通过Godot Input事件与真实页面按钮驱动，使用实际GPU渲染后截图；非真人试玩。每次使用新的隔离存档目录。

| 路径/必须成立 | 结果 |
| --- | --- |
| 新档菜单，继续禁用，第二关锁定 | 通过 |
| 开始第一关，3D角色/箱/目标可辨，三个目标完整可见 | 两档窗口截图检查通过 |
| 走一步、提示、暂停，暂停时棋盘/相机不受输入 | 通过 |
| 返回菜单，重建AppRoot后继续，计数及撤销历史保留 | 通过 |
| 旋转/俯视/复位/墙体模式不改权威hash | 通过 |
| 旋转后的第二关按屏幕到世界映射正确搬运 | 通过 |
| 第一关结算撤销/再完成、三关逐步解锁 | 通过 |
| 最后一关进入第一章完成，能回选关/主菜单，无第二章无效按钮 | 通过 |
| 最终完成清恢复槽，重启保留3/3成绩与设置 | 通过 |

实际截图位于工作区.dev-logs：v1-app-01.png、v1-app-02.png、v1-app-03.png、v1-app-finished.png及对应-min文件；v1-app-full-walls.png展示完整体素墙高。帮助过长时右栏滚动，观察控件位于上方无需先滚动查找；完整墙模式会遮挡部分地面，默认剖切模式供解谜。

## 干净源码检查

在D:/库洛笔试/.dev-logs/v1-clean-2023a21075064e03b133c558108a4075复制工程，排除.git与.godot；不复制game-skills。执行首次--import退出0，随后22脚本0损坏，App完整流程47/0。此项是独立源码副本复现，不是Git远程检出或独立可执行导出。

实际路径在验证中使用，运行产品不依赖这些绝对路径。该副本仅为开发证据，不加入游戏仓库。

## 命令与日志

README列出全部可复核入口。引擎命令统一为实际Godot二进制，加--path工程路径和--log-file工作区日志路径；GPU测试不带--headless，app_smoke用户参数为--capture/--minimum。

最终日志：v0-rules.log、voxel-core.log、v1-equivalence.log、v1-store-final.log、v1-ui-final.log、v1-view-final.log、v1-app-gpu-final.log、v1-app-min-final.log、v1-process-write-final.log、v1-process-read-final.log、v1-compile.log、v1-clean-import.log、v1-clean-compile.log、v1-clean-app.log。除退出码外检查SCRIPT ERROR/ERROR/BROKEN/FAIL；开发初期刻意失败的voxel-core-red.log不属于最终通过日志。

## 审查与剩余范围

独立Agent按game-review只读审查核心、会话、存档、3D显示、页面与目录，未发现有证据的HIGH/MED缺陷；没有把未实现后续功能作为本切片缺陷。

未验收：真人教学/趣味、其他设备、持续性能/内存、发行字体、独立导出包。尚未实现：攀上与重力/坍塌、危险、材质/组合/元素/复杂目标、编辑器、输入重绑定/连走及剩余四章。当前为第一章3D演示，不是五章产品最终完成。未自动Git提交或上传。
