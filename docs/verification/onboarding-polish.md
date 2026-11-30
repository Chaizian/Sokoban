# 试玩与引导收尾（仅第一项）

状态：本机引导/交互专项已验证，真人体验待反馈；更新2026-11-30。基线0.6.0。用户本轮仅授权优先处理试玩/引导；不开展性能、换机/DPI、源码冻结或GitHub交付。

本轮观察：原开场探查在默认视角未见大多数规则卡覆盖角色/箱/目标中心；该投影中心检查不等于全部遮挡或真人理解验证。命名存在霜块/霜障/冰障混用，拆胶悬停未说明必须已有组合；查看说明的鼠标入口不明显。

本轮修改：统一冰障名称；纠正水箱冷却对象（熔岩）；规则卡标题直接点明教学主题；底栏提醒指向物块/机关可看说明并保留爆破E入口及完整快捷说明tooltip；弹簧提示明确触发主体是箱子，胶合/拆胶提示区分普通两箱和已有组合，耗尽面明确不能再触发。规则层、地图、存档格式及镜头不变。

验收：17关教学/复习入口可重看；两档窗口主题标题完整、短正文无滚动、开场不挡角色中心、教学显隐/首步/撤销不改变棋盘；真实鼠标悬停能区分胶合/拆胶及真实动作后的一次性耗尽状态；菜单→首关移动/推箱→撤销/重开→暂停/提示/返回→通关/下一关的现有实际输入路径回归。性能与新发布包不在本轮范围。

验证限度：由Agent执行Godot输入/截图/规则重放，不冒充没玩过的真人；趣味、主观理解与难度跳跃仍等待用户安排的新玩家反馈。账户读取暂不可用，按单个小切片执行，无Agent派发、无购买重置。

## 最终结果：本轮第一项的本机检查完成

状态：verified（本机Agent输入与截图）；真人理解/趣味/难度跳跃 needs validation。执行：Codex，2026-11-30；未提交工作树，基于0.6.0。

- 新规则卡显示具体主题，底栏明确“鼠标指向”查看说明，完整快捷键仍保留在悬停与帮助中；爆破关保留E入口。
- 冰障/岩浆命名统一；水箱只冷却岩浆、火箱融化的是结冰水面，不暗示冰元素箱会被融掉。胶合与拆胶悬停区分两箱和已粘合组合，已使用胶面明确不能再次触发。
- 误按E时，传统关提示方向推箱，自动机关关说明无需E，有爆破点则指出E仅在该标记处使用；合法操作点原行为不变。
- c05_02只有提示文本修订及revision1→2，无布局、机关、目标或解法改变。与固定0.6.0逐关比较，17关Codec玩法hash全相同；core/services/game规则模块未改。

实际Godot4.7.2.stable.official.ed1daf0bf / Windows Mobile D3D12 / RTX3050Ti Laptop。图形测试串行、独立APPDATA、Start-Process Hidden，70～90秒超时，退出码与ERROR/SCRIPT ERROR同时核查。

| 验证入口 | 结果 | 证据目录 |
| --- | --- | --- |
| check_scripts_compile | 207脚本0损坏 | .dev-logs/onboarding-final |
| test_tutorial_guide | 109/0 | .dev-logs/onboarding-closed |
| player_guidance_ui，960/1280 | 各242/0；含17关、9个短开场主题、可见性、撤销/显隐/首步取景、误按E不改状态 | .dev-logs/onboarding-closed |
| player_guidance_ui，最终鼠标提示960 | 242/0 | .dev-logs/onboarding-mouse |
| app_smoke，960 | 56/0，菜单/移动/提示/暂停返回/继续/撤销/三关通关及下一关实际按键 | .dev-logs/onboarding-final |
| demo_navigation_polish_ui | 14/0 | .dev-logs/onboarding-final |
| demo_play_polish_ui | 53/0 | .dev-logs/onboarding-final |
| inspection_readability_ui | 503/0 | .dev-logs/onboarding-verify |
| inspection_mechanisms_ui | 37/0，真实鼠标查看及真实动作消耗胶面后提示 | .dev-logs/onboarding-verify |
| 17关玩法hash对照0.6.0 | 17/0 | .dev-logs/onboarding-closed/hash.log |
| 实际App开场探查 | 9个短开场均4行以内、无滚动、未挡角色/箱/目标投影中心 | .dev-logs/onboarding-closed/openings.log |

实际命令模式（图形脚本省略--headless；最小窗口附-- --minimum）：D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --script res://tests/player_guidance_ui.gd -- --minimum。启动包装、超时与stdout/stderr分离记录见上述各目录。首次503检查有18条失败，均为旧断言仅认“耗尽”；改为同时要求“已用过”和“不能再次”，保留原真实命令/消耗态/指纹检查，随后503/0，失败日志保留onboarding-final/inspection.err。

首次体验Must-hold：菜单开始/学习移动推箱/撤销/提示/暂停返回/继续/通关下一关，实际输入已查；17关规则/复习入口、主题与短卡可读、首步和教程显隐不改地图，已查；胶面状态与误操作消息，已查。不能由这些结果证明新玩家首次理解或难度合理；中心投影也不能代表全部朝向/边缘遮挡，仍待真人反馈。原玩具Page截图曾使用默认第一章标题，测试现按正式catalog设置真实章节与关内编号，最终截图以当前guidance-v2及intro-audit为准。

范围控制：本轮没有性能优化、换机/DPI、导出打包、源码冻结或GitHub操作；固定0.6.0 ZIP未覆盖。请在Godot打开本地工程F5查看本次修订，旧ZIP不含本轮改动。无运行Agent、测试或构建。

账户监控曾两次失败，期间保守单切片；最终读取恢复，5h剩52%、周剩61%，仅该时点账户共享采样，无购买或重置。新轮重新读取，勿把旧数值当实时余额。

2026-11-30主菜单文案修正：用户指出旧版成绩兼容说明属于开发信息。已移除CampaignStore加载旧成绩时生成的“关卡已更新/旧最佳成绩不沿用”警告，不再经菜单与其他页面warning通道显示。旧记录保留、成绩/解锁资格判定维持原行为；真正的读写失败、备份恢复、不可恢复存档提醒保留。未操作真实玩家存档、未清理进度。

验证：第二章旧布局迁移0失败，CampaignStore290/0，菜单旧成绩复现61/0（提示不显示、旧文件字节不变、旧分数不套新布局），恢复/损坏备份/未来版本GUI32/0，日志无ERROR/SCRIPT ERROR；diff检查通过。截图.dev-logs/menu-migration-clean-960.png。证据日志.dev-logs/menu-warning-fix/。修改本地工程，固定0.6.0包未重打；Godot F5重启查看。无运行任务、无Git提交推送。
