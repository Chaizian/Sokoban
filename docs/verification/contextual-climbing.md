# 地形约束攀登验证

更新：2026-11-28。执行者Codex主Agent与Descartes实现、Kierkegaard独立只读审查；未提交工作树。Godot4.7.2.stable.official.ed1daf0bf，Windows、Mobile/D3D12、RTX3050Ti Laptop。关联AC-119～122。

## 实施边界

contextual_climbing新能力、编辑器新草稿与独立演示已集成。箱子四面均可推，只有箱后固定实心地形挡住时方向登顶；墙需方向匹配梯面，未定义墙顶禁入；新版E没有攀爬候选。旧能力的定义/见证/存档保留原语义，正式12关未改；显式操作位和整套机关入口统一尚未实施。

## verified

- 专项：`--headless --path <工程> -s res://tests/test_contextual_climbing.gd`，修复前77项；新增五例非法梯面回归后82项0失败、退出0。主Agent日志`.dev-logs/contextual-invalid-ladders-green.log`，独立复核`.dev-logs/climb_independent_review/fix_recheck.log`。包括规则边界、净空、重推增益不消费、胶/重量/动态物体不误触发、显式climb绕过拒绝、编辑历史、公共见证与求解。
- GPU默认与最低960×540：`-s res://tests/contextual_climbing_ui.gd`，另加`-- --minimum`，均CONTEXTUAL GPU failures=0、退出0；日志contextual-gpu-default/minimum.log。真实InputEventKey完成推箱→echo不连爬→新方向登顶→墙梯→交付；编辑器27工具、梯面方向、草稿保存恢复、试玩返回。按钮信号/合成键盘不等同真人鼠标命中或理解通过。
- 公开演示见证contextual-climbing-witness.json：全部为move，R R D R U R D L L U，10动作/10移动/2推动；第2步玩家[3,3,1]，箱[3,3,0]，完整状态hash为f4cc12dc5aa52f20dd482d68617f20249c5d9634c53c4e20e83433a4b8ac0754。该路线是机制展示，非强制唯一解；公共求解器还能找到更短交付路线，不作为正式教学关质量通过。
- 三个独立进程：`./tools/verify_tagged_resume.ps1 -Godot <引擎> -Demo contextual_climbing_demo`，`.dev-checks/tagged_resume_9e6b7ae536e34c0386dea73346a32081/`，import PASS，save7/0、restore19/0、confirm5/0；恢复实际登箱局面与撤销历史，再重放完成及持久成绩。
- 修复后Windows原生：`./tools/verify_windows_build.ps1 -Godot <引擎> -ReleaseTemplate <精确版本release模板> -Graphics`，`.dev-checks/windows_1fd636c2f5e641179cc81c94e9925508/`，导入/配置/普通EXE导出/独立QA导出/QA/许可证全部PASS。QA从空目录运行，真实GPU最低窗口22项0失败，包括旧正式续玩、编辑/标签/重量/强化、新版纯方向推登交付及整态撤销、梯面JSON往返。普通游戏与QA是不同主入口，不宣称真人普通主入口完整首次体验通过。
- 资源路径检查：`python ../game-skills/gamedev/godot-nodes-scenes/scripts/check_godot_project.py .`，288文件0错误0警告、退出0，`.dev-logs/contextual-resource-paths.log`。git diff --check退出0，仅现有CRLF归一化提示。
- 主Agent检查最低窗口游戏和编辑器截图：梯框/横档、墙顶框与箱子可区分；截图contextual_gpu_minimum.png、contextual_editor_minimum.png。真实可理解性仍需用户试玩。

## 失败与修复记录

- 非法ladders为null/int/对象时，墙顶出生校验继续调用any，产生SCRIPT ERROR。独立审查确认MED；主Agent先加五例复现，再于梯面验证失败后立即返回结构化错误。独立82/0复核关闭MED，保留climb_independent_review/probe.log与contextual-invalid-ladders-red.log。
- 首轮整合回归test_fire_editor失败1项，原因是新增梯面后旧测试硬编码26工具；改27并保留旧工具索引断言，同时修正weighted editor同类断言。该失败不被当成全量通过，最终完整回归另追加。
- 首次恢复/原生import触发真实用户Godot编辑器设置目录写权限错误，未将其当通过；三个验证helper已隔离子进程APPDATA并恢复父环境。重跑通过，失败证据tagged_resume_56380fa676474017ac86a458b05c34d5、windows_8fbef40d91b24a1ba535180f751bfbb8保留。

## 未完成与恢复入口

正式第二至四章需逐关调整、重做命令见证及成绩/恢复迁移策略；审计发现c02_02、c03_01有无挡块登箱步骤，不能简单全局追加能力。第一章仍经典。

真人首次理解/趣味、所有鼠标命中、墙梯所有遮挡角度、最终字体/音画/性能、第五章、操作位统一与完整产品交付仍needs validation。无Git提交/推送，无账户重置/购买。

## 最终追加：分批回归与源码一致性

verified：87个不同检查入口最终均PASS。第一批冻结副本climb_final_89627b0e2b13492e96322c56f1900978，summary为`.dev-checks/.dev-logs/verify_dcf54e1706074ee48b55f9a9df9a8679/summary.json`，78通过、magnet UI因遗漏的26工具硬编码1失败。仅修正该测试工具数为27，保留磁力索引与行为断言；规则/UI/场景/数据/素材在两批之间逐文件hash零变化。第二批冻结副本climb_tail_2b5a65e6485746d7866aa5f47dfeecee，以`verify_project.ps1 -Graphics -FromScript tests/magnet_ui_smoke.gd`从失败入口续跑9项，全部PASS、退出0，summary为`.dev-checks/.dev-logs/verify_07f638c79f354997a8e3ef3852de2f34/summary.json`。合并去重证据`.dev-logs/climb-regression-coverage.json`为87入口0失败，**不是一次连续87全绿运行**；失败历史保留。143脚本0损坏。当前328个运行/资源/测试/工具文件与第二批冻结副本逐文件SHA256零差异，manifest为`.dev-logs/climb-final-manifest.json`。

verified：`verify_packed_build.ps1 -Graphics -Minimum`，`.dev-checks/packed_8c5c87ffc70243539b2f70583f96f76d/qa.log`，PCK22项0失败，导入/导出/空目录QA全PASS。与原生22项共同覆盖打包资源。

verified：原生普通主入口`output/KuroSokoban.exe --quit-after 90`从empty目录实际GPU启动，退出0、stdout/stderr无脚本/引擎错误；证据windows_1fd636c2f5e641179cc81c94e9925508/ordinary.stdout与ordinary.stderr。仅启动烟测，不作为完整人工首次体验。

全部自有测试进程结束、两个Agent已关闭；最后实读5h剩22%、周73%，警戒5%。本迭代未改变正式关卡文件及玩家真实存档。
