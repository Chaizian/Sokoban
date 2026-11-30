# Demo体验与画面打磨

更新：2026-11-29。状态：已实现、121入口分段回归通过；地面图标追加专项通过，最终导出记录见末尾。基线d82bab5 + UIv2工作树，未提交/推送。用户本轮明确继续开发至实际额度硬限，覆盖主动警戒收尾；不购买或重置额度。

## 已集成切片

| 任务 | 归属与修改 | 可观察行为 |
| --- | --- | --- |
| DEMO-POLISH-NAV | 主Agent，app_root | 关卡名称/状态分行，返回选关聚焦原关并滚动到可见处；音量立即试听，停止200ms后合并保存，离开/退出刷新；保存失败即时提示和重试 |
| DEMO-POLISH-CANVAS | 主Agent，editor_page/build_canvas | 画布滚轮缩放、中键拖动；缩放尽量保持指针下的格子，触及滚动边界时限位；失焦/隐藏结束中键拖动；不修改关卡或增加撤销记录 |
| DEMO-POLISH-EDITOR-HELP | 主Agent | 画笔说明随工具变化，解释平面地板-1层、角色/箱/目标0层，以及机关、元素规则；画布和缩放滑条有鼠标操作说明 |
| DEMO-POLISH-PLAY | Galileo交付、主Agent集成 | 弹窗类别/行动/离开入口分组，Tab/方向键循环可见按钮，Enter/空格激活焦点，底层输入屏蔽；保留原R→Enter重开 |
| DEMO-POLISH-VISUAL | Bacon交付、主Agent集成 | 环境/主光/补光与箱底/金属材质改善；相机45°/10°、4×MSAA、简洁边界、箱顶图标保持 |
| DEMO-POLISH-READABILITY | 主Agent | Windows方向阴影中等滤波3、shadow_blur=1；960规则卡宽280、正文16，首关短卡分四条减少遮挡，卡片不改变棋盘尺寸 |

不增加玩法键位或新机制，不修改RuntimeState、关卡、撤销语义或存档协议。显示层新增一个无阴影补光节点；不宣称所有设备性能达标。

## 实际专项证据

执行：主Agent及上述两实现Agent，一只读审查AgentWegener。Windows、Godot4.7.2.stable.official.ed1daf0bf、Mobile/D3D12、RTX3050Ti Laptop。下列日志位于工程外工作区.dev-logs，均隔离APPDATA，不覆盖真实玩家数据。

- NAV首次red8检查3失败，green8/0；独立审查发现两个MED：恢复焦点未跟随滚动、延迟保存失败无即时提示。新增真实故障注入red14检查4失败（nav-review-red），修复后nav-review-green/run.log **14/0**，exit0，无SCRIPT ERROR/ERROR。故障仅为本次唯一临时目录settings.json.tmp创建空目录，移除后用玩家重试按钮保存成功。
- Canvas初始red6检查4失败；实现后测试发现独立窗口仍有1280内容缩放、且初始自带目标数量假设错误，修正测试为真实逻辑坐标、目标增加一处；可滚动轴锚点误差<3px，未超边界时中键拖动60px滚动60px。canvas-nav-verified及editor-help-check **6/0**；原editor_workspace_ui和editor_palette_access_ui均failures=0，进程exit0。
- 菜单回归menu-polish-regression：settings_menu_v2 **33/0**、demo_menu_ui **55/0**、app_smoke **56/0**，exit0。
- 游玩专项两档各 **53/0**、教学最低窗口 **211/0**、高度 **19/0**，提升权限最终无证书ERROR；精确命令与失败历史见[弹窗验证](demo-play-polish.md)。随后窄卡改动以本次最终综合结果为准。
- 视觉独立三图双档及资产45/0见[视觉验证](demo-visual-quality.md)，该Agent日志含沙箱证书ERROR，不能当作clean PASS。主Agent最终visual-filtered/run.log提升权限复测三图failures=0、exit0、无ERROR，截图demo-visual-filtered-{c01_01,c02_02,c04_03}-1280.png。60个帧间隔样本均值0.81～0.96ms，最大3.29ms，仅该设备短样本，不是GPU耗时或全游戏FPS证明。

反映场景的截图与对话框截图分开检查：暂停/结算卡会覆盖中央角色，并非角色渲染丢失。HUD两档真实关卡测试、独立发布版和后续长时间体验不能相互替代。

## 集成验收与继续入口

全回归tools/verify_project.ps1 -Graphics进行中，工作区证据verify_2f44dd4e6d1940ec91072cd2e1422311。Windows导出tools/verify_windows_build.ps1 -Graphics进行中，精确引擎与模板4.7.2；已为packed_build_smoke新增设置双音量、页面离开落盘、App重建保持、首步棋盘矩形、目标点入口及画布导航验证。

两实现Agent已关闭，审查Agent复核修复中；所有结果以最终追加为准。上轮0.2.0-preview包仍保留，不包含本轮改动；新包完成后追加版本、摘要与路径。换机与真人试玩由用户处理，保持待验。

## 阶段完成追加

121个唯一入口分段最终全PASS：verify_2f44dd4e6d1940ec91072cd2e1422311前段、verify_343b111423314e26b0a96d2cc5de626c从test_action_feedback起59入口。原音量测试仍假定滑块每次变化同步写盘，22检查2失败；保留立即试听断言，增加300ms等待合并保存后再读盘，续跑通过。184脚本0损坏为第一阶段计数，新增地面图标测试后的计数需最终检查。Wegener静态复核两MED关闭、未发现新增明确HIGH/MED；读取主Agentred/green证据，不冒充其亲自运行。所有子Agent已关闭。

独立Windows第一阶段windows_e2e1c748689c4e4fb6c3904234d3c5ee：672检查0失败、普通预览EXE独立启动exit0、无ERROR；已打包0.3.0-preview，SHA256 9b0dbc67135e39f8cd305b10c4c6c4be70ab630207bd8eb370fbaf7af95dc148。该版不包含下述地面图标追加。

地面图标追加：lava/pond/frost/glacier依次用裂纹/波纹/雪花/双向滑行箭头，单网格单面、共享缓存、关闭符号阴影；目标共格时缩小到角落，保留中心菱形。悬停空地形可读规则，悬停目标/箱/人时可补充脚下特殊地形，不改规则。terrain-unit-clean/run.log 24/0，terrain-hover-verified/run.log 269/0，真实第四章三图完整见证与全部撤销，exit0且日志无ERROR。首次沙箱unit20/0含证书错误保留，不计clean PASS。图demo-visual-filtered-c04_03-1280.png在此阶段重拍为新符号，第一阶段样本原始数据仍在visual-filtered/run.log，不混称同次计时；terrain-icons-visual使用默认帧率上限，约16.6ms间隔，不能与无上限短样本直接比较。

上述121入口是在地面图标接入前后分批执行，底层core/数据未修改；新增两入口另行通过，合计123入口覆盖。最终Windows导出运行中：windows_9e501818e8b84ae1a0b2fe3da3e55b92，完成结果稍后追加。换机/真人体验仍由用户处理。

## 继续记录与编辑器快捷键追加

地面图标版导出windows_9e501818e8b84ae1a0b2fe3da3e55b92全部阶段PASS，672/0；0.3.1-preview包SHA256 775ed4a32547822bfb6962561b2ac8943a2a18c1b4f2ade0a112e252b689a5db。最终186脚本0损坏（final-polish-compile/run.log），节点/路径检查371文件0错0警告。该包仍不含下面后续源码改动。

DEMO-CONTINUE-SAFETY：有继续记录时误点开始挑战原本会覆盖唯一槽，red4检查2失败。现菜单显示上次关名，从头挑战先确认，默认聚焦“保留进度”；取消不写盘，继续恢复完整状态，确认从头开始。延迟确认回调带原菜单弱引用，离开原页后忽略，不能污染新页面。continue-safety-race/run.log 10/0，exit0，无ERROR。未增加广告、云存档或多用户功能。

DEMO-EDITOR-KEYS：Ctrl+Z撤销、Ctrl+Y/Ctrl+Shift+Z重做、Ctrl+S保存；只处理GUI未消费的事件，文本输入保留自身撤销；试玩/弹窗期间不处理编辑快捷键，先结束画笔事务再执行。red7检查3失败，editor-keys-green/run.log 7/0，exit0、无ERROR；按名称尚未应用时Ctrl+S也正确应用并存盘。重做red中的两项原来因未曾撤销而碰巧相等，不把它们称为已复现；green断言覆盖真实往返。

continue-safety-final回归：保护9/0、NAV14/0、菜单55/0、设置33/0、App56/0，均exit0；之后仅增加旧回调保护，专项10/0。HUD-probe审阅17关最低窗口初态，正式关stats均1行、棋盘高度310～312，无证据支持为统计行增加新重构。只检查初态，不称所有动态计数布局通过。

已在独立发布QA新增继续记录取消保护及编辑器CtrlZ/Y/S。新Windows导出与最终受影响GUI批次进行中；未提交推送。最新用量实读5h剩19%、周剩4%，本轮按用户要求继续，不在主动警戒线停止。

## 最后边界修复与源码检查

- 同帧连续滚轮原有锚点漂移：canvas-burst-red 7检查1失败；合并排队偏移、以草稿ID约束回调后green7/0。鼠标中键平移也累计进待应用偏移，不遗失连续输入。
- 混合手势：扩展测试初版误用SceneTree作用域常量，parse失败；改为Node常量后canvas-gesture-red2真正复现“中键拖动时左键误绘制”，13检查1失败。导航期间阻止左/右键开启画笔，green13/0；双轴平移、画布外释放、显式失焦通知、隐藏进入试玩及返回均保留草稿。失焦由notification模拟，不冒充实际桌面切换。
- 最终原workspace、快捷键和目标点/自动与手动机关说明回归均PASS，见canvas-gesture-green及editor-final-targeted。导入手动机关时，画笔说明不会错误声称自动触发。
- 组合键误触发：game-modifiers-red 11检查6失败，Ctrl/Alt/Meta+W和+R实际触发走路/重开；添加修饰键边界，保留Ctrl+Z撤销，game-modifiers-green中最终12/0、弹窗53/0、原简化操作10/0。Ctrl+Enter不确认暂停；Shift+Tab仍用于弹窗反向选择。新入口已注册，不增加玩家必学键位。
- 最终受影响46个GUI入口verify_50b9a94c18234350acfbb89360d7deda全PASS，随后混合手势/组合键专项按上述独立复测；加此前未改的规则/服务/数据与新单测，合计126个注册入口分批覆盖，不声称一次无中断全跑。底层core和正式关卡本轮无修改。
- source-final-032：重新导入exit0、189脚本0损坏；脚本路径检查371文件0错0警告，git diff --check通过。源工程生成必要新.uid，不包含.godot缓存、导出包或玩家存档的Git变更。
- 发布保护补强：普通工程配置在QA修改主入口前记录SOURCE-PROJECT.sha256；预览包必须同时匹配该摘要及运行资源摘要，并把project.godot纳入SOURCE-SNAPSHOT。旧构建缺少摘要时实测拒绝，且未创建目标包；不能把旧EXE配新源码元数据。PowerShell两工具解析0错误。

独立Windows在windows_cd829fc141c14395b014140a3f33a293、windows_ee130ff650ee41d684ab7a70d15104f8均677/0（精确以后者日志为准）；之后增加组合键QA与最后中键修复，最新构建正在运行，完成与包摘要必须另行追加。当前没有子Agent；用户本轮明确越过5%/周2%警戒，最新实读5h6%/周2%，继续实际验证与保存，不重置购买。

## 0.3.2最终发布包验证

windows_0160874ddcbe41fbbcc2b81200c91553全部阶段PASS，独立EXE QA **678检查0失败**，包含组合键隔离、继续槽保护和编辑器快捷键。其运行源含最后中键误绘修复。last-source-check最终 **189脚本0损坏、386文件路径检查0错0警告**；早期371为新增UID前计数，保留历史不混称同次执行。

包：工作区releases/KuroSokoban-Demo-0.3.2-preview.zip。SHA256：**b15c605a19435707af571a24ecbe2f7452982f52589b4a7acfb4a3fb397f9c8b**。普通EXE独立启动exit0、无SCRIPT ERROR/ERROR；final-032-package为日志，工程配置和全部运行资源SOURCE-SNAPSHOT核对 **0不匹配**。版本明确未提交工作区预览，source_commit=null、base_commit=d82bab5，不声称Git冻结；旧包不覆盖。

没有运行中子Agent、未集成实现或失败待修项；后续仅交付材料/源码复现检查。未Git提交/推送，换机与真人试玩由用户安排，完整产品扩展和其他GPU性能仍未全部验收。

## 源码交付复现与最后完整性检查

另存源码包releases/KuroSokoban-source-0.3.2-preview.zip：641个Git可见源码/资源文件，加运行摘要与BUILD-INFO，排除.git/.godot/日志/构建二进制/Skill资料库/个人存档。SHA256 **318c2123713ff5366fe48d8cd08ee138dba842136027493663710099cac9d07d**。这是工作树源码快照，不是Git提交或推送。

独立解压到.dev-checks/source_032_dc25048148d149aa82654d398a38c284，原无.godot缓存；使用精确4.7.2依次执行--import、tools/check_scripts_compile.gd、tests/run_all.gd、tests/test_campaign_store.gd、主入口--quit-after30，全部exit0、日志无SCRIPT ERROR/ERROR。实测189脚本0损坏、规则1058/0、存档290/0，证据在同名_evidence目录。此源码包内文档固定于封装时，本段后续复现证据保存在工作区记录，避免把ZIP自己的哈希写回包内造成循环变更。

Demo ZIP白名单检查10项，无QA/tests/tools/cache；SHA256SUMS逐文件核对0不匹配，git diff --check exit0。scripts/core和data/levels相对本轮基线无修改。最终运行源码/工程摘要匹配、玩家包和源码包均可交付；外机/真人反馈仍待用户安排，不标为正式产品全部完成。

最后已知余额为5h剩2%、周剩1%，本轮已按用户要求越过警戒线继续到此，尚未将“接近耗尽”冒充硬限已触发。所有测试/构建进程及子Agent已结束。下一轮先读取新余额、查看本记录与tasks顶部，再按用户试玩反馈推进；不要覆盖这些预览包、重复执行已完成的大切片或自动提交推送。
