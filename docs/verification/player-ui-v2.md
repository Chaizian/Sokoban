# 玩家界面迭代与验证

日期：2026-11-29。状态：已实现；专项及Windows导出验证通过，综合回归记录见末尾。对应用户菜单、设置、目标点工具、玩家文案和地图缩放五项反馈；覆盖AC-001～004及项目6.1～6.3中相关UI行为，不代表产品全部验收。

## 行为变化

1. 主菜单采用标题/行动区与方块插画双栏，统一面板、字体、按钮、焦点和输入控件样式。开发工具仍显式开启，玩家首页不展示开发进度；选关用章节卡组织，成绩留在选关页。
2. 设置仅由主菜单进入，选关页不再另设入口。声音、画面、游玩偏好、操作速查分四页，提供总音量、音效音量、窗口/全屏、五档窗口尺寸、自由选关、减弱菜单动画和恢复默认；没有音乐资源，不增加空音乐控件。Esc从设置/选关返回主菜单。
3. 编辑器基础栏常驻地板、墙、玩家、箱子、目标点、擦除；分类完整命名，可滚动，目标可以与箱/玩家同格，不再依赖查找深层分类。
4. 首次出现机制的关显示短卡，复习关不弹“没有新规则”；帮助保留详细规则。清理预算、后续制作等不应出现在正常玩家流程的文案。
5. 原因定位：旧版开场教学占用纵向容器空间，首步隐藏后空间返还棋盘。现将规则卡改为覆盖层，目标行维持固定高度；移动不自动隐藏短卡，玩家主动关闭/重看。

设置协议升为v2，合法v1迁移保留偏好与备份，新增sfx_volume/window_size，见data-schema.md。地图协议、关卡见证和计数规则不改。

## 实际验证

执行者：主Agent集成，两子Agent分别实现编辑器与教学，交回后关闭；主Agent审查diff、运行集成专项与导出。设备：Windows、RTX3050Ti Laptop、Mobile/D3D12；Godot4.7.2.stable.official.ed1daf0bf。所有测试存档隔离。

| 入口 | 实测结果 | 工作区证据（工程外） |
| --- | --- | --- |
| tests/settings_menu_v2.gd | 33检查0失败，含v1迁移、备份、真实控件/音效总线与保存 | .dev-logs/settings-menu-v2-final.log |
| tests/editor_palette_access_ui.gd | failures=0，目标可见、绘制、撤销及试玩返回 | .dev-logs/palette-v2-main.log |
| tests/player_guidance_ui.gd | 集成最低窗口211检查0失败；逐关初态、移动/撤销/关闭卡后的棋盘矩形 | .dev-logs/player-guidance-integrated.log |
| tools/check_scripts_compile.gd | 180脚本0损坏 | .dev-logs/verify_b51f874cea2445999ccbf7020f20a5fa/check_scripts_compile.log |
| 独立Windows QA | 664检查0失败，进程exit0，未检出SCRIPT ERROR/ERROR | .dev-checks/windows_f8cda6d61a594ba8b466cb8f479481f3/qa.stdout |
| 预览包普通EXE | 独立启动exit0、日志无脚本错误，SOURCE-SNAPSHOT资源摘要0不匹配 | .dev-logs/preview-v2-start/ |

命令：`tools/verify_project.ps1 -Godot <4.7.2引擎> -Graphics -TimeoutSeconds 300`。恢复失败入口使用`-FromScript <tests/入口.gd>`。导出沿用tools/verify_windows_build.ps1（-Godot/-ReleaseTemplate/-Graphics）和原发布流程；预览打包新增显式-Preview，仅允许版本后缀-preview，比较导出源副本资源摘要后生成SOURCE-SNAPSHOT.json；默认发布仍拒绝脏工作树。

保留失败记录：首次Windows构建QA检查本身通过，但快速页面切换出现延迟grab_focus访问已移除节点，不能判构建通过；在app_root统一改为弱引用+有效/可见检查，重导出上述最终版本通过。综合回归原app_smoke残留旧宣传文案断言，两次失败后改为检查真实入口；tagged_goals_ui/weighted_boxes_ui使用旧“货箱/目标”按钮名，改为“箱子/目标点”后继续。旧日志保留，不覆盖失败。

## 交付与未验边界

发布文件：工作区releases/KuroSokoban-Demo-0.2.0-preview.zip。SHA256：6914ddc15154a1a4554c1a9d3342b6918b23fce9e75bfbe526318c6fa8456fdc。这是未提交的工作区预览，VERSION明确source_commit=null、working_tree_preview=true及基线d82bab5；不称为新的Git冻结版本，0.1.0包保留。

样张：.dev-logs/menu-v2-960.png、settings-v2-960.png、guidance-v2/。已检查最低窗口菜单/设置和覆盖卡布局；不能从脚本驱动流程推断真人理解、主观美观或其他设备性能。规则拒绝后的布局检查通过注入结果刷新验证，并非每关真实墙边按键遍历。换机与真人试玩由用户处理，保持待验。未新增Git提交/推送。

综合回归最终追加：117个唯一检查入口按失败入口分段覆盖全部PASS。证据为.dev-logs/verify_b51f874cea2445999ccbf7020f20a5fa（前78入口PASS）、verify_08a230c26498461ab091f2816bb849b1（app_smoke起至chapter04_campaign_ui通过）及verify_73a8833fe01a438bbfccaac894ababa5（图形配对起最后18入口全部PASS）；合并取各入口最后一次结果，0失败。最后分段进程exit0，git diff --check exit0。当前无运行中测试/子Agent，未提交推送。
