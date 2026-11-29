# 顶部图标与独立机关模型验证

日期：2026-11-29。状态：已实现，有限自动验证；真人美术审核待完成。执行者：主Agent，未提交工作树。引擎：Godot 4.7.2.stable.official.ed1daf0bf；Windows / Mobile D3D12 / NVIDIA RTX 3050 Ti Laptop。

## 版本与范围

本轮基线：工作区 .dev-checks/art_baseline_2249f50fa4164f0ab67c7b4540891ded。早先 UI-CLARITY 的104入口与独立构建是历史证据，不替代本轮验证。改动为资产工厂、BoardView3D接入、相关材质图标测试与新的样张测试；规则与地图不在本切片范围。设计与来源清单见 ../art-direction.md。

## 实际执行

以下命令工作目录为工作区；`<Godot>` 为 D:/godot/Godot_v4.7.2-stable_win64_console.exe。

| 命令/入口 | 实际结果 | 证据（工程外，不提交日志） |
| --- | --- | --- |
| `<Godot> --headless --path 库洛推箱子 -s res://tools/check_scripts_compile.gd` | exit0，166脚本、0损坏 | .dev-logs/art-final-compile.log |
| `python game-skills/gamedev/godot-nodes-scenes/scripts/check_godot_project.py 库洛推箱子` | exit0，325文件，0错误/0警告 | 执行终端；不依赖该Skill启动游戏 |
| `库洛推箱子/tools/verify_project.ps1 -Godot <Godot> -Graphics -FromScript tests/app_smoke.gd` | exit0，32入口全部PASS | .dev-logs/verify_39e16cde54f6499ba5cdf23fbf6c275e |
| `res://tests/assets_visual_smoke.gd`，GPU默认窗口 | exit0，45检查/0失败 | .dev-logs/art-gallery.log；assets-gallery-1280.png |
| 同上，`-- --minimum`，960×540 | exit0，45检查/0失败 | .dev-logs/art-gallery-min.log；assets-gallery-960.png |
| `res://tests/clarity_ui.gd -- --minimum`，GPU | exit0，27检查/0失败 | .dev-logs/art-game-min.log |

32入口覆盖正式章节/编辑器/材质/重量/标签/自动机关/预测及UI；旧文字节点断言已改为真实模型属性检查，重量与目标语义仍由原测试覆盖。样张检查网格复杂度、主盒尺寸、图标存在及色系属性。1280样张由主Agent实际查看；最低窗口正式4-2截图也已查看。未把存在性检查当作首次辨认或艺术质量通过。

## 边界

此轮未重跑全部纯规则入口；表现层没有获得修改规则的职责。没有真人首次体验、色觉差异测试、全堆叠遮挡审计或性能达标结论。未重新验证PCK；Windows独立构建结果追加于下方。第五章、全部最终资源与完整产品验收仍未完成。未提交Git、未推送、未消耗重置权益。

## Windows独立导出追加

`库洛推箱子/tools/verify_windows_build.ps1 -Godot <Godot> -ReleaseTemplate D:/库洛笔试/.dev-tools/godot-4.7.2/windows_release_x86_64.exe -Graphics`：exit0，独立副本导入/配置/正式EXE导出/QA导出/QA/许可提取均PASS，QA为48检查、0失败。证据：.dev-checks/windows_832da200e1eb4c83868cfa0db72f803a，qa.stdout。普通KuroSokoban.exe在empty目录及独立APPDATA启动，`--quit-after 45`退出0，.dev-logs/art-native-main.log无SCRIPT ERROR/ERROR。此为启动与自动UI回归，不是真人完整流程。

与本轮基线哈希比较：scripts/core全部40文件及data全部41文件相同。收尾账户实读5h剩15%、周剩31%；无运行中任务。
