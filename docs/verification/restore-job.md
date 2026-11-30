# D1 恢复任务后端

状态：后端已实现并通过专项验证；图形集成待主Agent验证；更新：2026-11-30。关联：cold-restore-plan.md D1、R-011、完整继续/撤销要求。基线为 d82bab5 上的共享未提交工作树；本切片不提交或推送。

## 接口与边界

`CampaignStore.begin_restore() -> RefCounted` 先执行现有后台 `finish()` 屏障，再建立独立恢复文档及关卡定义快照。返回任务提供 `done/result/processed/total`，`step(max_commands=64,budget_usec=2000)` 和 `cancel()`。时间预算0不限制时间，仍受命令数限制；非正命令数归一到1以保证前进。单个公共规则事务不打断，2ms是软预算，不是帧率保证。准备、复制、摘要与终校验也可能超出预算。

`is_restore_current(job)` 先完成后台屏障，以所属Store、完整恢复文档SHA256、当前目录索引与当前玩法内容hash判定。显示标题不属于玩法hash；相同长度下早期命令、计数、used_hint改变均使旧身份失效。控制器另持有generation/屏幕守卫；任务不访问UI。

原 `_replay` 现在循环推进同一个RestoreJob；原协议结构校验复用 `_valid_document`，原命令、完成状态、终态hash、五类计数及used_hint校验/设置均集中在任务中。保留原失败文案，失败结果补充 `level_id/command_index`（0起索引）。最大10000条、序列化UTF-8最大4MiB。增量保存原逻辑保留，load_all启动行为不变，不包含D2。

取消清空内部Session和成功结果；末步完成但尚未移交时也可取消。失败不返回Session，任务不写盘、不修改源resume或派生摘要。结果成功后Session由调用方拥有，调用方应释放旧job引用。

## 执行记录

执行者：Codex；Windows；精确引擎 `D:/godot/Godot_v4.7.2-stable_win64_console.exe`，实测版本 `4.7.2.stable.official.ed1daf0bf`。

所有引擎进程用 PowerShell `Start-Process -WindowStyle Hidden -PassThru -RedirectStandardOutput ... -RedirectStandardError ...`，`WaitForExit(60000)` 超时后Kill；APPDATA隔离为 `D:/库洛笔试/.dev-checks/restore-job-elevated-appdata`。引擎参数如下：

```text
--headless --path D:/库洛笔试/库洛推箱子 --script res://tests/test_restore_job.gd
--headless --path D:/库洛笔试/库洛推箱子 --script res://tests/test_resume_summary.gd
--headless --path D:/库洛笔试/库洛推箱子 --script res://tests/test_campaign_store.gd
--headless --path D:/库洛笔试/库洛推箱子 --script res://tests/test_background_save.gd
--headless --path D:/库洛笔试/库洛推箱子 --script res://tools/check_scripts_compile.gd
```

- Red：API加入前运行新专项，实际报 `Nonexistent function begin_restore`，测试因运行时中断达到30秒超时；日志 `.dev-checks/restore-red.out/.err`。
- 沙箱首次实现验证：33项/0失败、exit0，但stderr含 `Failed to read the root certificate store`，不将其记为无错误通过。日志 `.dev-checks/restore-job.out/.err`。
- 按要求提权复跑：扩展专项45项/1失败、exit1，错误是测试把合法左移误当作规则拒绝；已改用当前关卡没有能力的wall_bomb命令，保留首次日志 `.dev-checks/test_restore_job.out/.err`。
- 提权相关回归：摘要24项/0失败、CampaignStore290项/0失败、后台保存234项/0失败；均exit0、stderr无SCRIPT ERROR/ERROR。日志 `.dev-checks/test_resume_summary`、`test_campaign_store`、`test_background_save` 的 `.out/.err`。

最终专项与编译结果在下方追加。

## 验证范围与交接

专项覆盖同步/分帧状态与命令历史/used_hint等价、命令数上界及最少推进、首步/中段/已完成取消、主文件字节与无新增备份、独立resume/definition快照、完整摘要/目录索引/Store归属、后台屏障、非法命令/终hash/五类计数/协议上限、10000步恢复及逐次撤销完整状态hash。

未执行GUI、帧采样、独立导出或干净源码复现；不据此声称D1整体UI或帧率验收完成。主Agent继续运行restore_loading_ui及图形取消/输入泄漏验证，维护其他文档与工具。本任务只写campaign_store.gd、restore_job.gd、test_restore_job.gd及本文。

## 最终结果（2026-11-30追加）

verified：最终提权专项 `RESTORE_JOB checks=45 failures=0`，exit0；包含10000条历史完整恢复和逐步undo指纹对比。全工程 `COMPILE: 201 scripts, 0 broken`，exit0。两项stderr为空，未见SCRIPT ERROR/ERROR。日志分别为 `D:/库洛笔试/.dev-checks/test_restore_job-final.out/.err`、`D:/库洛笔试/.dev-checks/check_scripts_compile-final.out/.err`。

只读复核：恢复规则仅一处实现，同步入口循环相同job；取消/失败释放Session，源文件无写入路径；现有campaign_store未提交改动保留。`git diff --check -- scripts/services/campaign_store.gd` exit0（仅换行提示）。UI、导出及干净检出保持needs validation，不外推通过。
