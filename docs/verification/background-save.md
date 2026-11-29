# 后台自动保存：性能与数据安全

更新：2026-11-29。状态：已实现，有限性能/功能验证；全工程回归最终分批覆盖结果已追加。主Agent实现；Goodall独立编写线程故障回归并只读审查。未提交工作树。引擎4.7.2.stable.official.ed1daf0bf / Windows / Mobile D3D12 / RTX3050Ti Laptop。

## 本轮变化

AppRoot的500ms自动保存改为提交深拷贝快照，后台单Store负责规则验证、JSON和原子写盘。主线程每帧只检查是否完成，完成后join并移交结果；工作线程不访问Node。活跃任务及待处理最新快照各最多1，连续输入不形成无界任务队列。同步写/读恢复入口先排空后台，切关/退出后不会收到旧局回写。失败快照保留在owner._pending，既有重试保存入口仍可用。完整设计见../decisions/0008-background-autosave.md。

文件协议与规则不变，读盘仍完整验证命令/状态/计数。未截断撤销历史，未调整画质。通关、载入、手动切关/退出的同步屏障仍可能等待，不能把提交线程成功当落盘成功。

## 同场景实测

入口tests/save_frame_profile.gd：真实1280×720 GPU窗口，第一关600步固定U/D历史；关闭VSync/帧率上限，热身30帧，三次保存，每次间隔再走两步；最终验证606步恢复。每个窗口至少90帧，后台版延长到任务完成，包含完成交接帧。不是关卡游玩全程FPS测试，不覆盖所有地图/硬件/系统缩放。

旧版本使用.dev-checks/windows_bdb5f7b141ef4effb1bd8360e6a4f853/game的源工程、同一脚本同步分支；新版本为当前源工程后台分支。均为Godot调试引擎实际GPU窗口，同一硬件，非编辑器内Profiling。发布版另有提交耗时与功能结果，不能直接当作同构发布版前后帧率对照。

| 三次采样 | 主线程提交ms | 窗口内平均帧ms | p95帧ms | 最大帧ms |
| --- | --- | --- | --- | --- |
| 旧同步第1次 | 148.223 | 4.015 | 3.774 | 151.265 |
| 旧同步第2次 | 40.194 | 1.119 | 2.060 | 41.533 |
| 旧同步第3次 | 45.135 | 1.190 | 1.370 | 46.363 |
| 后台第1次（310帧，包含冷后缀验证到完成） | 0.793 | 0.625 | 1.246 | 1.870 |
| 后台第2次（90帧） | 0.928 | 0.601 | 1.218 | 1.804 |
| 后台第3次（90帧） | 0.616 | 0.611 | 1.138 | 1.716 |

原始日志.dev-logs/async-frame-before.log、async-frame-complete.log。早期after/after-fixed/guarded仅为中间版本；最终表使用包含完整交接窗口的complete日志，不能用早期90帧片段代替。同步尖峰每窗口只出现一次，p95因此可能掩盖尖峰，最大帧和提交耗时一起看。均exit0、failures=0。没有据此宣称全游戏固定高FPS。

## 功能与故障测试

- tests/test_background_save.gd：最终206检查0失败，exit0，.dev-logs/async-service-green.log；隔离快照、单槽合并、撤销分叉、clear/切关同步屏障、错误提示与两种重试。工作线程慢写替身延迟80ms，主线程用帧等待；整体10秒期限。只操作独立user目录。
- 此测试真实发现并保留红灯：失败后flush_pending成功但owner._resume未更新；修复为写入成功同时更新内存恢复槽，红202项1失败→绿206项0失败。不同检查数来自失败后原本不可达的恢复校验得以执行。
- tests/test_campaign_store.gd：290/0，.dev-logs/async-store.log；tests/test_save_scaling.gd：failures0，async-scaling.log。保留坏档、备份、未来版本、篡改见证拒绝和长历史恢复。
- 线程析构原型曾产生一次SCRIPT ERROR：PREDELETE时调用自身finish方法。正常生命周期改为AppRoot._exit_tree显式finish，析构只join活动线程兜底；后续after-fixed/guarded/complete日志无该错误，失败日志未覆盖。

## 独立Windows发布模板

tools/verify_windows_build.ps1 -Godot <精确引擎> -ReleaseTemplate D:/库洛笔试/.dev-tools/godot-4.7.2/windows_release_x86_64.exe -Graphics：exit0，隔离副本.dev-checks/windows_1ee9d9d535c441949314ad9f585b5a78。导入/配置/普通EXE导出/QA导出/QA/许可提取均PASS。

发布QA662检查0失败，包括既有五章/编辑器、600步后台保存三次、最后新增第601步由退出屏障保留；qa.stdout记录600步主线程提交0.714/0.794/0.934ms。发布版没有同步旧版对应帧时间，因此只报告提交值，不虚构发布版加速比。

## 已知边界

CPU/GPU热降频、所有高级机关长局、10000步的内存/恢复时间、其他线程资源竞争与独立发布版全程帧曲线尚未专项验证。后台整体完成耗时仍随历史增长，但不会在正常游玩帧里同步重演/写盘；加载、通关与退出等待仍需后续按实际测量处理。强杀/断电可能损失最后尚未提交的输入，原子备份保护上次有效存档，不承诺零数据损失。

没有Git提交或推送，没有购买/重置额度；未更改前四章或第五章地图/规则。下一入口是实际用户长局体验反馈，而非继续降低画质。

## 最终故障修复与发布复验

独立只读审查发现MED：owner仍有profile待保存时，后台resume成功会清空警告/隐藏重试按钮。新增tests/background_save_ui.gd真实执行首关完整见证→profile临时路径被测试目录占用→成绩保存失败→撤销→后台恢复槽成功→警告/重试仍可见→解除故障重试→新Store确认成绩及未完成局面均可恢复。冻结旧副本1ee9运行同测试exit1，26项2失败；当前修复exit0，26项0失败。原始日志async-warning-red.log与async-warning-ui.log。

修复为成功结果仍检查owner.has_pending，GamePage收到实际_warning而不是仅据result.ok清空。独立复核确认MED闭环，没有新增HIGH/MED；审查Agent已关闭。后续报告不能把早期1ee9/aa178构建当作警告修复后的版本。

最终Windows独立副本.dev-checks/windows_94edb46741ff4010a190f450b4b8eb5d：所有构建阶段通过，662/0，提交0.571/0.778/0.611ms。最终PCK副本.dev-checks/packed_73f1bc2b7a1c4779856860812a41fadb：import/export/qa通过，662/0，提交0.731/1.293/0.680ms。两者exit0且日志无SCRIPT ERROR/ERROR。实际发布版结果不混用为同构旧版发布帧率对比。

最终编译175脚本0损坏，async-final-175-compile.log；路径检查334文件0错0警告。当前scripts/scenes/data/assets共126运行资源与最终Windows副本逐字节一致；编辑器、关卡数据和core与本轮前版本一致。

完整回归verify_9d875f4188c84cb09f92f605a5060708在editor_ui_smoke的“viewport mouse drag places continuous wall stroke”出现一次失败；34项1失败，日志保留。该时段其他图形导出验证并行，原因未被证明；不能直接归因环境。其他图形构建结束后，从该入口串行复测及后续UI，verify_c73c532241b34f1d807d24f9272ecdbd，该入口34/0。编辑器产品代码未改动，不用降低测试要求掩盖失败；需保留该偶发性记录，不宣称一次全绿。

本轮最新账户实读5h剩27%、周剩20%；保持5h5%警戒线，没有重置或购买。切片只完成已确认的后台保存瓶颈，未派发新的大开发任务。

## 回归收尾

完整首批80入口通过后editor_ui_smoke失败；串行尾批从该入口继续，33入口全部PASS、exit0，覆盖所有剩余界面、第五章实际键盘流程、包含完整交接窗口的帧测试及真实保存故障UI。按脚本ID合并最终结果为113个入口全部有通过记录；不是一次连续113全绿。最后成功的编译为175脚本0损坏；新增故障入口也已单独编译和GPU运行。原始失败日志、原因未确定和串行复测版本边界保留。

最终普通游戏及QA输出在Windows_94edb46741ff4010a190f450b4b8eb5d/output；普通KuroSokoban.exe在切换QA主场景前导出。所有工具进程/子Agent已结束，无待集成代码。没有Git提交推送、存档清理或付费操作。
