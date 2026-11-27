# 材质机关、离线见证与反馈验证

日期：2026-11-26；版本：当前工作树（未提交）。状态：有限切片已集成、自动规则/真实GPU通过，非完整产品完成。

## 本轮交付

- SpringRules：E触发固定射程单箱运输、全路径预检、承载/箱上载物拒绝、落地公共重力与整事务撤销。
- IceRules：本次方向惯性、箱先人后、障碍前/非冰出口停、无支撑立即重力；修复首个冰格地板消失仍横向越洞的问题，有红后绿回归。
- PortalRules：双向成对、每对象每命令至多一次、静止不反弹、出口占用拒绝整个原动作；与弹簧/冰组合及跨高公共落地。
- 图形编辑器12种笔刷；弹簧射程/承载、冰面覆盖、传送配对ID，保留已有任务物与单笔历史；单端传送可存草稿但不能导出有效关。
- SolutionWitness：完整命令见证随关卡保存/导出，导入不盲信，公共规则重放验hash后可只读逐步/自动回放，布局变化剥离旧证明；2秒/10000命令预算、取消/超时unknown。
- ActionFeedback：代码生成基础音效，SFX→Master；主音量百分比与静音持久化。无音乐、无第三方音频，未宣称听音或LUFS达标；无显示服务不播放。

## 实测

环境Godot4.7.2.stable.official.ed1daf0bf，Windows Mobile D3D12，RTX3050Ti Laptop GPU。tests均隔离存档。

最终整合命令：`tools/verify_project.ps1 -Godot D:/godot/Godot_v4.7.2-stable_win64_console.exe -Graphics`。36入口全部PASS，退出码0，无SCRIPT ERROR/ERROR/WARNING；证据工程外`.dev-logs/verify_1c472ec746854a678ab88fba12596557/summary.json`。该次portal35/0与witnessUI11/0，随后仅补边界测试，定向portal38/0、witnessUI12/0通过；未修改生产逻辑。

| 范围 | 实测 |
| --- | --- |
| 全脚本 | 78个，0损坏 |
| 弹簧 | 规则65/0，数据/恢复/求解35/0，编辑44/0，GPU两档各9/0 |
| 冰面 | 规则40/0，数据/组合/恢复/求解25/0，编辑313/0，GPU两档各9/0 |
| 传送 | 规则补测38/0，数据/组合/恢复/求解39/0，编辑89/0，GPU两档各10/0 |
| 离线解法 | 模块54/0，GPU11/0（两档），退出校验异步补测12/0 |
| 反馈/设置 | 18/0（PCM样本边界、事件优先级、预览无声音触发、分贝/静音/保存恢复）；真实GPU播放路径有运行，无真人听音记录 |
| 旧内容 | 第一章1014/0、第二章311/0、原存档290/0、规则1058/0及原菜单/编辑闭环保留通过 |

独立SPR审查、ICE/PORTAL事务与Loader审查、见证异步/信任/回放审查均无明确HIGH/MED；均为静态只读，不能替代运行。新增首冰格支撑及跨高传送用例由主Agent实施。中途一次总回归恰逢模块Agent写测试出现解析错误，交付后完整重跑通过，不把中间输出当最终证据。无显示音频测试最初有WAV播放退出释放警告，已限制headless不播放并显式stop释放，复测无警告。

## 视觉与边界

已目视检查spring-initial.png、build-editor.png，portal-editor-1280.png的12笔刷和witness_ui_1341484/replay.png已目视核对；临时材质通过形状/晶纹/双环与编号区分。截图在工程外.dev-logs。无透明高墙，正交45°/10°保持。

正式目录仍两章六关。新增三个演示不伪装第三章正式关；粘附组合、弹射撞碎、磁力、电路、流体、元素、后半章节、生成器、重绑定/连走、最终美术/字体/音量细分及Windows独立导出未验收。Windows导出模板未安装。无Git提交/推送、无配额重置/购买。


## 无缓存源码副本复现

复制源码到工程外`.dev-checks/materials_b8a288829e724e3598b6588cb89cc59d`，排除.git/.godot，无skill目录。实际Godot首次`--headless --editor --import --quit --path <副本>`退出0且无错误，然后副本的verify_project.ps1 -Graphics完整36入口全部PASS。最终证据`.dev-checks/.dev-logs/verify_e5213e018e7a45af82978000ead1c631/summary.json`，包含portal新增38项与见证UI新增12项。原工程已生成必要.gd.uid侧车。副本不是Git干净检出或独立导出，不能据此宣称最终发布验收完成。


## 最终轻量补测

在36入口全通过后，仅扩充测试、未改生产实现：解法UI新增本机关卡保存确实含witness、保存后dirty状态正确，两档GPU各14/0（witness-ui-final.log / witness-ui-final-min.log）；原校验中退出检查包含其中。设置实际SpinBox连接/实时增益/磁盘重载补测，GPU21/0（feedback-ui-final.log），无退出音频资源警告。资源路径/UID检查器核对160文件，0错误/0警告；git diff --check退出0（原大部分源码尚未跟踪，不能把此命令当完整审查）。

所有实现和审查子Agent已交付关闭，未留运行进程；下一实施计划见glue-implementation-plan.md。必要源文件/UID已保存，开发日志和无缓存副本均在工程外，不属于游戏交付资源。
