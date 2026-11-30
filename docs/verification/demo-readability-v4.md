# Demo窗口、观察与编辑总览

日期：2026-11-29。基线：d82bab5 + 已验证0.3.2工作树；当前为未提交预览。状态：实现与专项通过，完整回归进行中。两实现Agent按文件归属交付已集成，Nash只读审查未发现明确HIGH/MED；均已关闭。账户本轮启动5h/周100%，沿用用户持续到硬限要求，未购买/消耗重置。

## 已实现

- 设置页实测鼠标打开、滑条调整、标签页、分辨率下拉键盘选择、Esc只关闭弹出菜单、偏好开关及恢复默认。恢复默认不修改通关成绩和继续局面；减少菜单动态确实停止插画计时，恢复后重新运行。
- 放大窗口时同时计算标题栏/边框和可用屏幕位置，不再只限制客户区。设置状态显示实际画面尺寸，提示尺寸可能按屏幕适配；无设置协议升级。单屏实测可用区1920×1020时，客户区1902×973，完整窗口恰位于可用区内。多屏/DPI变化待测。
- 编辑器新增总览、100%和比例；4～48像素/格，小格简化轮廓，目标与箱形可共存。总览取最大可容纳的整像素，滑条步长1，滚轮仍每次4像素；100%精确32像素。视图更新不刷新未提交名称、不占撤销历史。
- 排队缩放偏移同步用于当帧指针采样，避免滚轮后立即落笔偏一格；新建/成功载入（包括同ID）会结束旧笔划并取消排队导航。
- 悬停显示当前高度、元素、材质、重量、图形要求、已归位/不匹配及脚下地形；补齐落石/喷口/梯面。方向描述与当前画面投影一致，旋转镜头后旧卡隐藏。落石和箱子读取RuntimeState，目标匹配调用公共GoalRules；不改变规则。

## 实测证据

Windows RTX3050Ti Laptop、Godot4.7.2.stable.official.ed1daf0bf、Mobile/D3D12。全部测试独立APPDATA，超时、隐藏启动，日志位于工作区.dev-logs。完整命令模式见两子记录：[总览](editor-overview.md)、[观察](inspection-readability.md)。

| 检查 | 最终结果 | 证据 |
| --- | --- | --- |
| 设置真实首次使用 | 28/0，鼠标/键盘，成绩与恢复哈希保留 | settings-first-use-routing、inspection-integrated/settings_first_use_ui.log |
| 窗口含边框适配/模式往返 | 7/0，节点与DisplayServer模式一致，分辨率控件禁用/恢复 | window-geometry-modes-clean/run.log |
| 编辑器总览双尺寸 | 24/0，24×24全边界、边缘落笔、名称/undo保留 | overview-integrated/editor_overview_ui.log |
| 同帧缩放落笔/载入隔离 | 16/0 | zoom-paint-final/editor_canvas_navigation_ui.log |
| 原快捷键/工作区 | 7/0及failures=0 | zoom-paint-final/ |
| 基础观察双尺寸 | 各501/0；后续最密组合最低窗口503/0 | inspection-final-*；inspection-dense/run.log |
| 喷口/梯面/动态落石 | 26/0，四方向独立投影比较、公共见证下落及全撤销 | inspection-integrated/inspection_mechanisms_ui.log |

清洁专项最终exit0、日志无SCRIPT ERROR/ERROR。失败保留：设置初版使用Viewport.push_input未同步输入与嵌入窗口路由，后改Input.parse_input_event并使用正确window_id；鼠标打开的菜单首个Down只聚焦首项，按真实焦点循环选择目标后通过，没有为错误测试假设修改业务。尝试隐藏主窗口被Godot拒绝，移除此测试操作后模式7/0清洁通过。窗口适配真实red3检查1失败后green3/0。缩放立即落笔真实red15检查1失败后green15/0，再补同ID载入至16/0。喷口range初版测试将JSON数值9.0直接转字符串导致四项失败，按整数语义修正后26/0，业务未放宽。

## 集成与交付进度

131入口全回归进行中，证据verify_e2399722c5ed4ee987fa08db6f4ea988。独立Windows构建windows_3845675bcd674fb8a12184ddd9daa878全部阶段PASS，精确QA计数以下方追加为准，不能把专项当全回归。

独立Windows最终682检查0失败、全部阶段exit0。预览包releases/KuroSokoban-Demo-0.4.0-preview.zip已封装，SHA256 `67792f4908ad680e96027e9004b71889b880b91f6aa9ad8b356ef60b09ebb8e8`，运行源与原project摘要一致。旧0.3.2游戏/源码包保留。新增package_source.ps1按已测运行包清单封装源码，静态PowerShell解析0错误；用旧0.3.2运行清单配当前源码实测拒绝、未创建目标目录。当前继续粘合箱观察小切片，因此0.4.0不代表后续改动。

未验：真人辨识、多屏不同DPI与极小可用屏幕、所有密集堆叠的近邻检索。仍为屏幕近邻检视，不宣称物理射线精确拾取。源码未提交推送；0.3.2游戏/源码包保留不覆盖，当前工作树需新预览包。

## 完整回归完成追加

verify_e2399722c5ed4ee987fa08db6f4ea988最终131入口全部PASS，进程exit0，逐项均无SCRIPT ERROR/ERROR；首项194脚本0损坏。普通0.4.0 EXE从空证据目录独立启动，退出0、日志清洁，证据ordinary-040。此回归对应胶组合观察切片前的版本，后续相关UI须重新验证，不能将131全部重复计为新改动实测。

源码交付工具增补：package_source.ps1核对已测Demo的运行文件和原project摘要（含新增文件遗漏检查），只打包Git可见白名单源码及必要UID，生成逐文件摘要和明确的工作树元数据。verify_source_archive.ps1将新源码ZIP解压到独立无缓存目录，核对逐文件摘要，再按README执行导入/全部脚本/规则/存档/主入口；图形启动使用-Graphics。两脚本PowerShell解析通过，真实正向验证须待当前切片新包完成，不能仅据静态解析记交付通过。

## INSPECT-GLUE集成

Laplace交付3文件后关闭，主Agent审查实际helper/测试范围并集成。专项130/0；主Agentverify_ed3568afaeab49ffbdaa49a3f448e7c9六个图形入口全部PASS，包括原密集观察503/0和新胶组130/0；source-final-041导入exit0、195脚本0损坏。脚下地形在物体卡上缩成短摘要，独立地形完整规则保留。独立Windows QA新增公共自动见证中的2箱/总重2、只读指纹和确实到达胶组状态检查，当前正导出验证；不是仅用单元测试代替导出。

独立Windows追加失败历史：windows_1c6eae034e0741ef804db62c632a4071为683检查1失败，唯一失败“witness exercises bonded inspection”。所选automatic_mechanisms_demo通关见证没有经过胶合，新增覆盖条件不成立；没有规则故障证据。已改为已有glue_demo见证前7步（DRRUUU + glue L），验证真实2箱总重2、只读和全撤销，再重新导出。保留原失败日志，不记为通过。

Windows重跑windows_f77db244f6e44ed081a44bfecdc87035所有阶段PASS；胶合演示公共7步确实创建组合，读卡后全撤销初始指纹一致。集成截图专项glue-integrated-capture为131/0（原130加PNG保存），最低窗口图已人工查看，组合重量/倒计时/目标/冻面均完整位于卡内。截图.dev-logs/inspection-glue-960.png是合法测试组合，并非第一章正式布局。

0.4.1独立Windows精确结果685检查0失败，包含真实胶合见证与完整撤销。游戏ZIP SHA256 `6122c224674d797e522bc2c53995f6ffc457ee725a0c5522ac32f88478ab748f`；包内10文件摘要0不匹配。最后路径检查398文件0错0警告。源码配包工具对旧运行版本、缺少新增运行文件摘要两种情况均实测拒绝，未创建输出目录；正向封装等待文件弹窗专项交回后统一快照。

文件弹窗专项已交付并由主Agent审查，Agent已关闭。Godot嵌入FileDialog（非Windows原生）960×540/1280×720各31/0：真实鼠标入口、文件名焦点Enter导出/导入语义一致、Esc取消、CtrlZ/Y/S不泄漏到底层非空历史/脏草稿。测试仅直接准备文件名及滚动到高级按钮，不声称真人找入口体验；未发射file_selected信号冒充确认。registry现133入口，131基线完整覆盖+胶组和文件弹窗增补专项分批覆盖；不宣称133一次连续全绿。原先“文件弹窗键盘未测”已缩小为原生Windows选择器/列表方向键/覆盖确认等未验边界，详见verification/editor-file-dialog.md。

## 源码ZIP独立复现最终追加

首次源码封装失败：source_84f81b9457b34bb1b7e15b483c9ff341在执行导入前，摘要检查即拒绝缺失.editorconfig。实查文件Windows属性Hidden；Compress-Archive跳过隐藏文件。改用.NET ZipFile.CreateFromDirectory后重封装，失败文件/目录留在releases/*failed-hidden*，勿作交付。旧0.3.2 ZIP实查也缺.editorconfig/.gitignore/.gitattributes；其运行/编译证据仍有效，但源码完整性以新版替代，不再推荐旧源码。

修复后的0.4.1源码ZIP为663源文件+BUILD-INFO/SOURCE-FILES/RUNTIME-SNAPSHOT，SHA256 `615ca6e381c586e8e36f1312c82d4c4ef78c66a59e983b74275c6738e122114a`。verify_source_archive.ps1 -Archive <该ZIP> -Godot <精确4.7.2> -Graphics在source_f53a78e2e5764c69a679589922ffd57a独立解压，663摘要0错、无额外未列名文件、原无.godot；导入/196脚本0损坏/1058规则0失败/290存档0失败/实际图形主入口均exit0且日志清洁。两新专项通过统一runner verify_6eef89ea2176445a8b1e4a9b72453caa。所有Agent已关闭，无待集成实现，未Git提交推送。

当前继续额外长局10000动作压力专项，新增long_session_soak仅测试，不改变运行包；不包含在已封装663文件源码ZIP中。结果必须单独追加，不提前宣称一万步性能达标。

## 0.4.2历史上限提示及长局增补

长局10000命令压力发现实际UI缺陷：Guide通用受阻覆盖已有history_full准确说明。已补集中映射；普通无图形箱的标签说明与目标统一为“无图形标签”。不改规则/历史上限/保存协议。精确失败、采样纠正和最终14/0见long-session-soak.md。主Agentguidance-cap-final：教程单元与实际player_guidance_ui均PASS；verify_a34bfb7bb5d84d319b816379b8f1b36b四个观察/文件弹窗入口全部PASS。新导出windows_8b79520eaf77473b8d6b6c867d7d1810所有阶段PASS，最终计数以qa.stdout为准。source-final-042导入exit0；待封装后独立源码复现。不将新增专项称为133入口重跑。

0.4.2检查点已交付：Windows685/0；游戏SHA256 f1587627b3dbf2d7571ed897c8ef8f4df407962ad57ecbc675674cda9289e69c，源码SHA256 23725289cae5df449dec33548ec59c55a067f0c660e3abb2543bc3aa5cdce73a。source_4bb7f8977ebc40918a7a05a3d446b265独立解压666源文件摘要一致，导入/197脚本/1058规则/290存档/图形主入口全PASS。该检查点不含后续继续摘要缓存。所有旧稳定包保留。

后续RESUME-SUMMARY小切片：仅派生菜单摘要，以完整_resume JSON摘要+目录索引+玩法内容hash作键，内容变化重新公共重放，返回只含ok/error/index的副本；真实restore_session不缓存可变会话。load_all复用第一次有效性证明，主菜单不再仅为显示继续按钮恢复完整Session。缓存服务18/0，存档290/0、后台206/0、长存档缩放0失败、菜单55/0和继续保护10/0。第一版专项把title误当玩法hash变更导致17/1，按Codec现有忽略标题的契约修正测试，另用体素种类变更验证玩法失效，没有放宽产品验证。10000长局增补19/0：首次摘要1902.869ms，热查询17.304/16.257/16.894ms；真实冷读+恢复4186.985ms，仍保留冷恢复限制。最终独立审查/导出/新包需追加，不能把0.4.2说成已含此优化。

RESUME-SUMMARY最终24/0，补后台join后缓存失效、目录索引交换/恢复、错误说明一致；只读审查Agent已关闭。主Agent后续文件弹窗高版本负例两尺寸各38/0，拒绝时保留全部草稿及磁盘字节。source-final-043导入PASS，Windows QA685/0，正封装0.4.3。此后仅tests/docs/UID变化，无运行资源变动，已测构建仍与RuntimeSnapshot一致。

0.4.3独立源码最终source_aa88a367c299407b85f13e00801a95fb：669源文件摘要一致，导入/198脚本0损坏/1058规则0失败/290存档0失败/图形主入口全exit0且日志清洁。游戏SHA256 84d12520ceffd66dec9248f8b27163c6aefd89e5b76331c5e637181300324a04，源码35e6243b177475d42ffa2a169caa718b41386c1888cfadd65b993dd569c3aa53。路径检查404文件0错0警告，diff --check通过。

随后空闲缓存释放小切片：acknowledge_sync_save原有线程已结束/同步成功边界内，只有owner恢复文档为空槽或commands为空才清worker旧_save_replay、身份及旧_resume副本。非空历史保留原增量缓存，不改变存档或撤销语义。待一万步内存和新Windows构建完成追加，不把0.4.3声称包含该后续修改。

空闲历史释放最终：后台234/0、继续摘要24/0、图形一万步19/0，撤销后静态内存138315450bytes（基线138283578），非空缓存保留、清空后新保存/恢复通过。Windows windows_88e9bf0b134b4de4af24d3b22eab4906全阶段PASS，准备0.4.4游戏/源码匹配包。详见long-session-soak.md追加，R-011复杂/反复场景保持开放。

0.4.4最终源码source_d34ee36ac10b4d088f49712a93e1305a：669文件摘要一致，导入/198脚本/1058规则/290存档/图形主入口全PASS。游戏ed4076efaf690c5d5a0ffa8e84c194864cf9c0f51a050f86b137e7519857354e；源码554209ef2d0371bccd70cd29301d144be1d2951975f24c76f079b24b6b275c43。包内10文件摘要0错、diff --check通过。

审核整理0.4.5仅更新README/玩家版本文字、文档索引/检查点，不改运行资源；沿用windows_88e9bf0b134b4de4af24d3b22eab4906实测685/0并以封装脚本逐文件核对，不能说新增代码再次全跑。包内文档为封装时快照，最终ZIP摘要/解压复现与中文空格路径启动证据在工作区本记录追加。

## 0.4.5最终审核包

游戏ZIP SHA256 abae53ba3e1ec0cd1bccd92d07e5bc422b3b9236145a718440042404bbad5346；源码6f3f9fc804badf3d48059b1c5c0acc3d49189e6faece1d38d4c93befa7386225。运行与已验0.4.4逐文件完全相同，95项（含原project配置）摘要0不匹配；遍历隐藏运行文件也无清单遗漏。游戏ZIP白名单10文件、无QA/开发目录/缓存，SHA256SUMS0错。

source_c72f765baa3d44e489cd6f2175cb8160独立解压669源码摘要一致，无额外未列文件；原无.godot。导入、198脚本0损坏、1058规则0失败、290存档0失败及实际图形主入口全exit0、日志清洁。普通EXE另在.dev-checks/独立试玩 路径含空格/解压 游戏下运行，从空工作目录启动，APPDATA为“用户 存档”，exit0、无SCRIPT ERROR/ERROR；不依赖源码或引擎安装。

源码校验负例source-negative_b4fc0691fca64ec196e0879501c2733c：只改README字节而保留摘要，正确拒绝“Source digest mismatch: README.md”；恢复README后加入unexpected.txt，正确拒绝未列名文件，两次均在导入执行前拒绝。原有旧运行清单/缺少运行清单项/Hidden漏打包失败历史保留。负例不作交付，不会影响原包。

所有实现与审查Agent已关闭，没有未集成代码。没有Git提交/推送、没有购买/使用重置权益。用量接口曾短暂读取失败，未当作充足或耗尽；最后成功读取5h剩4%、周85%，按用户要求越过警戒完成交付核对，不能称硬限已触发。最终源包是不可变封装快照，此后工作区仅追加验证记录/恢复入口，不造成运行版本错配。

后续：用户安排换机/真人反馈；一万步冷恢复仍约4秒，复杂机制反复长局与跨设备性能待测，R-011保持开放；不能把本机Demo验证当全部产品完成。准确游戏/源码入口为releases/README.md。

发布索引最终核对：releases/README.md游戏/源码链接与实际ZIP、旁置.sha256和包内VERSION/BUILD-INFO逐项匹配；版本0.4.5-preview、精确引擎一致、source_commit=null且working_tree_preview=true，没有冒称Git冻结。可选CIM系统进程枚举被沙箱拒绝，未升级权限或据此保证全系统进程状态；各本轮测试/导出对象的WaitForExit与exit0证据齐全，无已知未完成作业。最后余额5h剩3%/周85%，仍未声称实际耗尽。

低额继续设计：cold-restore-plan.md为后续未实现方案，明确约4秒冷恢复分帧、软预算、取消/generation、共享同步验证实现、未知恢复槽保护及D1→D2验收顺序。不纳入0.4.5已验功能，也未为加入新计划再次改包。实际导出截图packed-editor.png已目视复核：最低窗口主要按钮、常驻目标点图例与网格未裁切；这不是外部玩家可用性反馈。可选系统进程枚举限制不影响各子进程退出实测。

最后交接已写tasks顶部：最近实读5h1%/周84%，没有把99%已用冒充硬限；没有本轮未完成测试/构建/Agent或未集成代码。当前运行代码与最终包95摘要一致；后续只写了冷恢复设计及交接记录，固定ZIP不改动。新阶段需重新读余额。最终包/来源/版本边界与已知冷恢复、外机/真人限制均保留。
