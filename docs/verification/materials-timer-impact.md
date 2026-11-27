# 组合材质、限回合胶与撞击验证

日期：2026-11-26。构建：当前未提交工作树；执行者：主Agent、专项实现Agent及独立只读审查Agent。Godot 4.7.2.stable.official.ed1daf0bf，Windows/Mobile D3D12，RTX3050Ti Laptop。

## 已运行专项（verified）

| 检查 | 结果 |
| --- | --- |
| 整组冰面 | 11检查，0失败 |
| 整组传送 | 25检查，0失败 |
| 限回合时钟与撤销 | 23检查，0失败 |
| 组合数据/磁盘恢复/见证/编辑参数 | 91检查，0失败 |
| 两个组合/计时演示实际GPU | 46检查，0失败 |
| 撞击纯工具与事务 | 43检查，0失败 |
| 公共落体、岩石、角色排除、组下落/撤销 | 15检查，0失败 |
| 撞击开关/草稿/JSON/历史与真实绑定 | 40检查，0失败 |
| 撞击演示GPU、预览/取消/恢复/完整解 | 18检查，0失败 |
| 资源/UID路径检查 | 200文件，0错误，0警告 |

主Agent规则命令使用 `D:/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path D:/库洛笔试/库洛推箱子 --log-file <工程外绝对日志> -s res://tests/<脚本>.gd`。GUI去掉--headless，截图加 `-- --capture`；最低窗口另加--minimum。当前整合脚本tools/verify_project.ps1 -Graphics含上述公开入口，不依赖外部skill。

证据：工作区.dev-logs/impact-falls.log、impact-ui.log、impact-preview.png、impact-complete.png，以及组演示同名截图。独立撞击审查.dev-logs/impact_review_20261126：43/0、15/0及额外12/0边界探针；未发现具体复现的HIGH/MED。审查进程存在证书读取错误，不能把该日志称为全清洁；主Agent最终检查单独以退出码和SCRIPT ERROR/ERROR扫描为准。组/时钟也有独立只读审查，不替代GUI或真人测试。

## 全量与源码复现

首个47入口完整回归通过，日志.dev-logs/verify_e38cd26e0d644d51b83b25b9303fd930/summary.json。增加撞击后的首个51入口批次在editor_ui_smoke鼠标拖绘失败（其余已执行条目通过），保留日志.dev-logs/verify_9bada9d0deb64339a7f2e83e5ff17905。该时刻曾并行启动另一GPU编辑器检查，存在窗口/鼠标事件干扰可能（inferred）；不直接认定生产缺陷，也不丢弃失败记录。随后单独运行editor_ui_smoke退出0、34/0，日志.dev-logs/editor-recheck.log。

限回合编辑器最低窗口截图已目视核对：胶模式、回合控件、13笔刷和左右画布可见。第一条截图命令误用相对--log-file导致user://..目录错误，虽然断言92/0，该次不能作为无错误日志通过；稍后使用绝对日志路径重跑，见追加记录。

无缓存源码副本.dev-checks/materials_2e3b247a16294c0b93164e90db6fd6f6/game，由robocopy /E排除.git/.godot，包含必要UID，无game-skills。首次 --headless --editor --import --quit 退出0，尚在串行执行51入口最终复核；结果在下方追加，不预写通过。这是源码副本，不冒充Git干净检出或发行导出。

## 保留的验证缺口

主线仍三章九关；新三个演示有公共见证，不声明最优/唯一。新表面规则使旧混合胶关内容hash变化，旧对应局面/成绩不直接复用，文件保留；见materials-integration.md。真人首次理解/趣味、最终字体美术、听音/响度、性能指标与Windows独立导出仍needs validation。当前无导出模板，未运行发行版本。竖向胶组、剩余体素/元素、第四/五章与原扩展仍为正式待实现内容。未Git提交或推送。

## 最终追加（verified）

源码副本首次导入退出0；51入口全部PASS，所有exit_code=0且无超时，通过日志SCRIPT ERROR/ERROR扫描。98脚本0损坏。准确证据目录：`.dev-checks/materials_2e3b247a16294c0b93164e90db6fd6f6/.dev-logs/verify_366a64c9b6af41a39f0b197258e6f0ac/summary.json`。原工程与副本scripts/scenes/tests/tools/data逐文件SHA256核对无差异；后续只改文档。没有Git基线提交，因此不称干净Git检出。

随后原工程串行最低窗口检查：group_materials_ui_smoke46/0，impact_ui_smoke18/0，test_group_materials_data含截图92/0，退出码均0，正确绝对日志无前述路径错误。日志.dev-logs/group-materials-min.log、impact-min.log、timed-editor-gpu-final.log。原尺寸组/撞击18与46通过，加上最低窗口构成两档检查。已目视核对撞击预览及最低窗口胶编辑布局；真人可读性仍待审核。

一键命令：`./tools/verify_project.ps1 -Godot D:/godot/Godot_v4.7.2-stable_win64_console.exe -Graphics`。资源路径命令：`python game-skills/gamedev/godot-nodes-scenes/scripts/check_godot_project.py 库洛推箱子 --json`（可选开发资料库，不是游戏运行依赖）。原工程git diff --check退出0，但大部分源码未跟踪，不能将此等同全部新增文件审查。当前无运行中实现/审查Agent及测试进程；不自动提交/推送。

最低窗口截图追加目视核对：impact-preview-min.png预览按钮完整、棋盘与落点可见；timed_glue_demo-held-min.png余量HUD可见、组悬挑与高度关系可见。右侧观察帮助可滚动；体素文字标签较密，保留最终美术/可读性打磨项，不将其算真人审核通过。

最终额度读取：5小时剩10%、周剩27%，按工作区警戒规则停止新大任务并完成交接，未将额度消耗至0；没有重置或购买权益。所有实现/审查任务已关闭，测试已结束，源码未提交/推送。
