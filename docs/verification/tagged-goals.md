# 图形标签配对验证

2026-11-27，未提交工作树，Godot4.7.2.stable.official.ed1daf0bf、Windows Mobile/D3D12、RTX3050Ti Laptop。关联EX-001/AC-107～110，规则契约tagged-goals.md。

规则Agent先观察正确失败，初版115/0；主Agent从TAG前固定C04源码副本独立提取十二关content_hash及initial_state_hash，保存在本目录tagged-goals-baseline.json。新增基线断言后规则152/0，日志工作区`.dev-logs/tag-core-final.log`，旧十二关身份逐一相同。编辑器专项含可玩/真实Page分支59/0，日志tag-editor-final.log。

初版GPU默认和最低窗口各66/0：11动作两箱停错目标仍未通关、全撤销、19动作/19移动/6推正确配对、徽记与HUD、图形绘制/保存/试玩/返回/导入导出。命令见tagged-goals-witness.json；本地平面搜索只提供候选，最终由公共Session与真实键盘重放，不声称唯一或最优。

独立审查发现1项MED：目标标签居中放在箱体下方，错箱覆盖后只剩颜色边框。已改为面向相机的格沿真实深度标记，旋转/俯视更新，不用穿墙绘制。新增四方向占用目标检查和截图后默认GPU79/0（带capture，无capture为70项），日志tagged-ui-visible-goals.log，截图tagged_ui_1542713；主Agent已检查默认错配截图，方/圆目标均可见，独立复核待追加。

79入口首轮在test_ice_editor发现1项布局回归：标签选项新起一行挤出预览高度。已将选项并入原工具行，仅箱子/目标显示；原313项专项修复后0失败，日志tagged-ice-editor-layout-fix.log。保留失败批次`.dev-checks/tagged_3aa2c2f3fc74409eab2d2a3fda2b16ff/.dev-logs/verify_e0c1df6ba1134f43ba0b0afc2d9fac09/summary.json`，不将首轮写成全通过。修复后全量待追加。

`tools/verify_tagged_resume.ps1 -Godot <引擎>`创建无缓存源码副本，仅在副本内建立受控测试目录，正式十二关及玩家档案不变。import、独立save/restore/confirm进程均退出0：保存几何满但标签错配的局面；恢复确认未完成，11步完整撤销后完成正确见证；再次启动确认成绩和空恢复槽。证据`.dev-checks/tagged_resume_96e80ddb8b074a6b859e1b7b2ddee262/`。不是仅同进程重建Store，也不声称测试关已进入正式章节。

本切片只有静态四标签；目标变色、元素状态/朝向/同步目标仍未实现。新增演示与编辑创作不冒充第五章。真人首次认知、最终材质/字体、性能、Windows发行仍待验证。未Git提交推送、付费或重置账户。

后续复核：第一次格沿修复在旋转180°时仍被角色遮挡；已改为面向相机两角的同形徽记，独立审查核对默认/四方向/俯视六张实际截图，MED关闭。最终定向GPU87/0（带capture，日志tagged-ui-corner-tags.log，截图tagged_ui_1526784）；没有用节点visible断言替代截图检查。此前TAG冻结副本79入口全PASS/131脚本0损坏，证据`.dev-checks/taggedfinal_2e16c0d3e07f4900914f0c75b284e55a/.dev-logs/verify_46b69fbe26904379ba058d9f55aa9cb3/summary.json`，该批次早于双角与WEIGHT，最终集成以新批次为准。


## 最终集成结果

2026-11-27最终集成：独立无缓存源码副本首次import退出0，82入口全部PASS、134脚本0损坏，资源引用272文件0错误0警告。证据`.dev-checks/integration_f7410df3e4bd4db197a260058ba0805d/.dev-logs/verify_ec859d4e4ea0407281e75250f916e668/summary.json`。源工程313个脚本/测试/场景/数据/工具/配置/图标与验证副本逐文件SHA256一致（.dev-logs/final-source-manifest.json）；git diff --check退出0，仅提示现有CRLF归一化，未改用户既有设置。

本批次包含双角目标徽记、独立属性覆画、旧普通箱替换语义及24工具数量断言修复；之前失败批次保留，不覆盖。PCK16项通过见packed-build.md。独立进程标签恢复工具参数化后再次全部PASS，证据.dev-checks/tagged_resume_3fb6a86b3112486bb17b48221a53377d/。全部子Agent和自有测试进程已结束，无未集成代码；无Git提交/推送。
