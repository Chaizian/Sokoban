# 重量与搬运力量验证

2026-11-27；未提交工作树，Godot4.7.2.stable.official.ed1daf0bf、Windows Mobile/D3D12、RTX3050Ti Laptop。EX-004有限子集、AC-111～114；不含一次强化、拾取、多角色或第五章。

规则1171/0（含固定种子1000次撤销、四种力/重组合、冰/传送/弹簧、标签/元素/磁力独立、旧十二关基线），另弹簧65/0、胶37/0、标签152/0。编辑初版62/0；主Agent新增已有重箱标签回归实际红63/1→修复绿63/0；新增元素/金属覆画双向回归红65/2→修复绿65/0。最终相关编辑水72/0、火41/0、冰元素20/0、标签59/0、磁力0失败，日志工作区`.dev-logs/final-fix-test_*`。仍需最终完整批次，不外推已通过。

初版GPU默认和最低各23/0：力1推重2失败不计数/历史，中文反馈与重2/力2标记，3动作/2移动/0推磁体运输及撤销，24工具、强力角色手推单重箱、草稿/试玩/返回/JSON。早期23/1是测试错误地把导出自动附加的合法witness当作布局差异，已用content_hash校验语义；保留weighted-ui-first.log。新增重2金属箱覆画triangle与目标triangle后GPU24/0，日志weighted-ui-tag-green.log；最低最终结果待补。

首轮82入口在test_water_editor发现2失败（普通箱刷不能移除水、未清除无用能力）；已恢复“质量/标签不变时普通刷恢复无元素木箱”的旧行为。同时独立审查指出元素刷/金属刷互相清除另一维度，已分别只修改该维度并补红绿回归。失败批次保留`.dev-checks/weightfinal_c8cd697097884b69989377933602cc0f/.dev-logs/verify_1110bd6b88a04d109bc3a7d68077635b/summary.json`。不以首轮结果认定全量通过。

独立进程恢复命令：`tools/verify_tagged_resume.ps1 -Godot <引擎> -Demo weighted_boxes_demo`。无缓存副本import及save/restore/confirm各退出0，无脚本错误；恢复完整状态并撤销后公共命令通关，最后独立进程确认成绩和空恢复槽。证据`.dev-checks/tagged_resume_e511d5f33a56434d9100bc76870227b4/`。目录仅在副本添加测试资源，正式十二关和玩家存档不变。

最终完整回归、图形复核和PCK结果待补。真人体验、字体/音画、性能和独立Windows EXE仍待验收。未Git提交推送、购买或重置账户。

修复后默认GPU24/0、最低GPU24/0（weighted-ui-tag-green.log、weighted-ui-final-minimum.log），包含重箱的标签覆画与实际目标配对。独立只读审查复核重箱标签、元素/材质独立和旧普通箱替换语义，MED均关闭；未由审查者复跑Godot。PCK最新16/0见packed-build.md。最终82入口曾到旧magnet_ui因数量仍写22失败，实际磁力过程其余19项通过；已仅更新为24并保留原工具索引，完整批次重跑中，不提前标通过。


## 最终集成结果

2026-11-27最终集成：独立无缓存源码副本首次import退出0，82入口全部PASS、134脚本0损坏，资源引用272文件0错误0警告。证据`.dev-checks/integration_f7410df3e4bd4db197a260058ba0805d/.dev-logs/verify_ec859d4e4ea0407281e75250f916e668/summary.json`。源工程313个脚本/测试/场景/数据/工具/配置/图标与验证副本逐文件SHA256一致（.dev-logs/final-source-manifest.json）；git diff --check退出0，仅提示现有CRLF归一化，未改用户既有设置。

本批次包含双角目标徽记、独立属性覆画、旧普通箱替换语义及24工具数量断言修复；之前失败批次保留，不覆盖。PCK16项通过见packed-build.md。独立进程标签恢复工具参数化后再次全部PASS，证据.dev-checks/tagged_resume_3fb6a86b3112486bb17b48221a53377d/。全部子Agent和自有测试进程已结束，无未集成代码；无Git提交/推送。
