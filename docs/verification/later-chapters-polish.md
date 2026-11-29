# 第三四章迁移与首轮体验打磨

2026-11-28；状态：已集成、最终回归进行中。Godot4.7.2/Windows/Mobile D3D12/RTX3050Ti Laptop。执行：主Agent集成/图形/导出，Confucius第三章、Nietzsche第四章，Gauss只读审查。全部为未提交工作树，不Git提交推送。

## 已实测范围

- 第三章3关revision2，几何零改变，新见证只含move/operate，第一关改走原走廊代替空地登箱；计数动作/移动/推为32/31/3、27/24/2、34/31/2。规则新专项4014/0，含1000次合法动作撤销检查；日志.dev-logs/chapter03-new-controls/final.log。
- 第四章3关revision2，几何零改变，第二关磁力站[6,2,0]绑定dispatch；计数27/27/11、30/28/5、18/18/5。专项794/0，日志c04-new-green.out。历史preview仍revision1，正式与preview分别使用新/历史见证。
- 第三/四章旧档迁移专项均0失败：真实旧完成/旧局面，加载新版拒绝旧最佳和旧恢复，保留原文件并提示，第一章仍有效。样本tests/fixtures/chapter03_revision1、chapter04_revision1。
- 新版第三章正式GPU最低窗口111/0；第四章正式最低窗口484/0，包括新版命令逐步与纯规则态交叉核对、恢复/解锁/结算。日志later-c03-gpu-min.log、later-c04-gpu-min.log。自动按键/按钮信号不等同真人理解/趣味或全部鼠标命中。
- 打磨：侧栏常用按键常驻，长机制说明可展开；32工具按四类展示，切类不会继续绘制隐藏旧工具；操作位形状/图标/配色复用原程序化体系，只有当前站位高亮目标。polish-ui-final-min.log无失败，主Agent看过最低窗口游戏/编辑截图；最终外部字体/正式美术/听感及性能仍待验，不宣称FPS提升。
- 独立只读审查无confirmed HIGH/MED，未实测的鼠标位置/全部角度如实保留。主Agent随后发现campaign测试预览段混用了新正式见证，改用历史fixture；修复后1958/0，later-campaign-fixed.log。第一轮失败保留，不把旧版预览当新版产品通过证据。

全96入口与最终修复后原生正在重验，结果后续追加。未完成项：真人首次理解/趣味、所有最低窗口鼠标命中、最终字体/美术/音画资源、性能测量。第五章按用户要求暂缓，正式范围未删除。

## 最终追加（覆盖进行中状态）

verified：96个不同回归入口分批最终全部PASS，去重结果`.dev-logs/later-polish-coverage.json`；**不是一次连续96全绿**。完整整合批次summary为工作区`.dev-checks/.dev-logs/verify_0a75e40ce02a4220aab9258943ec02f7/summary.json`，规则/服务/内容/迁移通过，tagged UI因旧测试未切物体分类失败。随后侧栏关卡说明改为常驻52字以内摘要，完整说明保留在帮助；对最终展示版本重跑全部GPU入口（verify_4405a28ed2cc4cc8819baa17ec430bae），同样在旧tagged脚本处失败。修正tagged/weighted两项图形测试先切物体页后，尾批verify_a9343c4670374f0bb0d4cec9bb50cf60从tagged入口6项全部PASS、退出0，包括最后polish_ui。历史失败保留，测试改动没有放宽规则或数据断言。

verified：最终摘要化版本全部脚本解析153/0，日志polish-latest-compile.log；资源引用301文件0错误0警告。当前356个脚本/资源/测试/工具与最终尾批副本polish_tail对应路径逐文件SHA256零差异，manifest为`.dev-logs/later-polish-manifest.json`。UI专项默认/最低窗口均通过（最终minimum polish-ui-final-min.log，默认包含于最终尾批）。第三章最终最低窗口摘要化111/0，截图c03_02-initial-min.png由主Agent复查。

verified：最新原生构建windows_3150d4e078a94facbcbe7b52af6ac026全阶段PASS，最低窗口实际GPU QA35/0，包含第二至四章正式九关键盘公共见证及编辑/恢复/撤销；普通主入口从空目录GPU启动--quit-after 90退出0，stdout/stderr无引擎或脚本错误。普通主入口仅启动烟测、独立QA才执行组件流程，不宣称人工完整首次体验通过。PCK packed_b42cadc6cfa845ca8485820207d9cd86为摘要化与最终切分类细节前版本，35/0，不能外推最后展示版本的像素一致。

第三/四章旧档迁移分别0失败，旧成绩/恢复按内容hash隔离，原文件保留；第一章经典/第二至四章新版现已统一正式目录。独立静态审查无confirmed HIGH/MED，未测试项如上保留；两个实现与审查Agent均关闭，自有测试进程结束。最后实读5h剩15%、周60%，进入预警收尾，警戒线5%；无Git提交推送或购买/重置。
