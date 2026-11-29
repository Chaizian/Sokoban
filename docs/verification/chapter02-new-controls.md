# 第二章新版操作验收

2026-11-28；状态：实施中，未验收。契约chapter02-controls-migration.md；Godot4.7.2/Windows/Mobile。新关卡由Faraday制作，主Agent负责集成/迁移/图形/打包；正式其他章节不属于内容修改范围。

待验证：3份revision2正式定义、全部move/operate见证、全态撤销重放与计数、第二关爆破站/北口落石/南口通路、新输入无法隐式登空地箱；正式菜单/存档/结算/章末GPU及编辑器试玩往返；旧版profile/resume保留不改写且提示失效；完整回归与导出版本真实键盘游玩3关。

迁移红测已执行：test_chapter02_migration在尚未替换内容前按预期4失败，证明能够检测未迁移内容、旧成绩套用、旧恢复套用和缺少提示。旧输入样本在tests/fixtures/chapter02_revision1，不作为正式关重复发布。原始红测日志.dev-logs/c02-migration-red.log保留。

真人理解/趣味、其他章节迁移、第五章及最终产品验收不自动算通过。命令/退出码/证据在实施后追加；不Git提交推送。

## 最终追加：已验收的有限范围

verified：第二章3关revision2正式生效，几何/实体初态零变化。第二关参考路线改用原台地换面，固定detonator位于[4,4,0]作用[5,4,0]；三关移动/推动/动作分别24/11/24、42/14/43、27/12/27。原专项311/0、新版专项623/0；完整权威态逐步撤销重放及危险分支通过，终态hash见chapter02-design.md。搜索/最优性/其他解未验证。

verified：旧档test_chapter02_migration退出0，真实完成旧c02_01、保存旧c02_02局面，再加载新版正式目录；旧记录保留、旧成绩不套新版、旧恢复拒绝、提示可见、加载前后两文件SHA不变、第一章有效记录仍认可。

verified：正式菜单→第一章解锁→第二章三关新版键盘→第一关局面跨App恢复→通关/下一关→章末→重启成绩，默认与960×540 GPU均118项0失败。最低窗口另带capture运行退出0，日志c02-capture.log，主Agent查看c02-c02_02-min.png确认站位标记/侧栏提示和棋盘可见。合成按键与按钮不代表真人理解或所有鼠标命中。

verified：91个不同检查入口分两批最终全PASS。首批summary工作区`.dev-checks/.dev-logs/verify_966be69e36c74c99bc756bbc6b61df51/summary.json`为58通过、1测试断言失败；失败是JSON数字数组与整数数组直接比较，不是关卡/站位错误。实现Agent改用CellSpace转换后623/0，从该入口续跑33项全部PASS，summary为verify_690cd9355c3141e7ac714d7014e7e0d0/summary.json。两批规则/数据/见证不变，仅该测试修正，去重汇总.dev-logs/c02-coverage.json为91项0失败，**不称一次连续91全绿**。148脚本0损坏、296资源引用0错误0警告。当前341个源码/资源/测试/工具文件与最终尾批副本SHA一致，manifest为.dev-logs/c02-source-manifest.json。

verified：Windows隔离构建windows_93f24966fba24d04800956daa150ccfe普通EXE/独立QA导出成功，最低窗口真实GPU QA29/0，包含第二章三份正式关卡的方向/E/Enter见证。PCK packed_24e94eb3e8a2409e9c8f440cda1fa9bd同样29/0。QA为独立入口，不宣称普通主入口完整人工首次体验通过。

独立Darwin只读复核新路线623/0和旧档迁移0失败，无confirmed HIGH/MED；日志review-c02-route.stdout、review-c02-migration.stdout。两个Agent均关闭，自有测试进程结束。最后实读5h剩51%、周65%，警戒5%；无Git提交推送/账户购买重置。第三/四章尚未迁移，下一入口为第三章三关操作位与新攀登布局/见证，不扩第五章。
