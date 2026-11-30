# 项目文档索引

2026-11-30经典模式100关已接入源工程：[规则、分页、存档与来源验证](verification/boxworld.md)。每页20关共5页，独立于五章主线；现有0.6.0固定包不包含。

本轮仅试玩与引导：[本机检查与边界](verification/onboarding-polish.md)。当前源工程含该修订，固定0.6.0包不含。

2026-11-30当前视觉版本0.6.0：[画面/HUD验证](verification/visual-polish-v6.md)、[视觉方案](visual-polish-plan.md)、[HUD专项](verification/hud-visual-polish.md)。0.5.4为上一固定检查点，下面的历史阶段说明不覆盖本轮结果；配对包与最终图形状态以tasks最新段及发布索引为准。

本轮入口：[恢复、退出与编辑画笔](verification/demo-restore-polish.md)。后续最终包及验证状态在该记录追加。

2026-11-30当前切片：0.5.1启动按需验证/分帧继续配对包已独立复现，0.5.2追加保存失败退出与恢复移交修复。专项33/0及退出后磁盘哈希通过，继续32/0、覆盖保护10/0、设置28/0、205脚本加载通过；最终构建/源码结果见verification/quit-save-failure.md追加。无新提交推送，真人/外机仍待用户安排。下方旧版本描述为历史。

2026-11-30 D1分帧恢复：[实现/验证](verification/restore-loading.md)、[后端](verification/restore-job.md)、[ADR-0009](decisions/0009-incremental-restore.md)。0.5.0候选，最终回归与配对包状态以tasks最新记录为准；0.4.5是上个已交付恢复点。D2未实施。

审核入口：[Demo检查点与未验边界](demo-status.md)。

2026-11-29当前审核版0.4.5-preview：运行资源与已验0.4.4一致，统一交付说明与检查点。独立Windows685/0；窗口/观察/编辑总览、继续摘要、长局缓存释放及源码复现见[本轮验证](verification/demo-readability-v4.md)、[继续信息](verification/resume-summary.md)、[一万步压力](verification/long-session-soak.md)。包内文档为封装时快照，最终ZIP摘要及复现结果在工作区验证记录追加。

最新体验/画面迭代：[Demo打磨与验证](verification/demo-polish-v3.md)，含弹窗键盘操作、编辑器画布导航、地面符号与设置失败反馈。

最新界面迭代：[菜单、设置、编辑工具与规则卡](verification/player-ui-v2.md)。0.2.0-preview为未冻结工作区预览，覆盖下方旧版界面描述。

更新：2026-11-29。当前Demo：5章17关、图形编辑器、自动机关与后台保存；源工程精确Godot4.7.2。当前状态以tasks.md最新记录和对应verification为准，旧文档中的历史章节数量/输入版本不覆盖已实现现状。

- [玩家操作与发布包说明](demo-play.md)
- [换机与真人试玩表](demo-playtest.md)：用户安排执行，尚未通过
- [Demo收尾验证](verification/demo-release.md)
- [开发阶段与恢复入口](tasks.md)
- [产品范围](product.md)、[架构](architecture.md)、[游戏规则](gameplay.md)、[数据协议](data-schema.md)、[编辑器](editor.md)
- 关卡：[第一章](chapter01-design.md)、[第二章](chapter02-design.md)、[第三章](chapter03-design.md)、[第四章](chapter04-design.md)、[第五章](chapter05-design.md)
- [逐关教学](tutorial-audit.md)、[顶部图标与机关造型](art-direction.md)、[资源来源](assets-sources.md)
- [测试计划与历史证据](test-plan.md)、[风险](risks.md)、decisions/中的架构决策
- 最近验证：[第五章](verification/chapter05.md)、[后台保存](verification/background-save.md)

更早的索引/状态堆叠保存在history/docs-index-before-demo.md；保留事实历史，不作为当前试玩说明。

下一阶段设计：[冷恢复等待优化](cold-restore-plan.md)，仅工作区后续方案，未实现，不属于固定0.4.5源码ZIP或已通过功能。先D1继续过程分帧，再D2启动验证；取消、未知恢复槽保护与共享验证契约见正文。
