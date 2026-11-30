# D4 保存缓存独占交接

状态：已实现、局部验证；更新：2026-11-30。执行者：Codex，未提交工作树。主Agent负责最终diff、集成、native构建和源码复现；不更改已固定0.5.2配对包。

## 范围与实现

verified：原后台worker保留增量重放Session，join后owner无缓存，同历史同步保存会重新构造并完整重放。现在仅在Thread.start之前将owner的缓存及身份键移给worker；wait_to_finish之后移回owner，包括写盘失败的路径。移交后源Store清空引用和键；live GameSession始终只作深拷贝快照来源。worker运行期间owner没有缓存。原单线程、单待处理槽、pending交接与同步屏障不变。

verified：同步保存仍使用原_verify_save_incrementally，检查关卡身份、公共命令前缀、合法后缀、最终指纹和计数。未修改协议、规则或Store API。空历史同步成功确认时释放owner缓存，worker仍为空。旧后台234断言仅调整两处缓存驻留位置断言，未删除行为断言。

inferred（静态审查）：Thread.start返回错误时，线程尚未启动，将缓存移回owner，保留_queued与失败结果，后续可重试。needs validation：没有实际制造Thread.start失败；按任务要求未增加生产故障hook。

## 实际验证

引擎：D:/godot/Godot_v4.7.2-stable_win64_console.exe，--version输出4.7.2.stable.official.ed1daf0bf。

PowerShell运行前设置 `$env:APPDATA='D:/库洛笔试/.tmp/d4-appdata'`。每项实际命令形式如下（替换TEST，stdout/stderr合并至下列日志）：

```powershell
& D:/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path D:/库洛笔试/库洛推箱子 --script res://tests/TEST.gd --quit-after 1800
```

新增专项基线与后测使用`--quit-after 3000`。帧退出上限不是墙钟硬超时；实际成功运行各约2～3秒。先前Start-Process硬超时包装未产生Godot日志，未计作验证证据。首次未隔离运行产生user日志/存档不可写失败，未计作性能基线。

| 入口 | 实际结果 | 日志（D:/库洛笔试/.tmp/） |
| --- | --- | --- |
| test_save_cache_handoff，修改前 | 31检查/7失败，exit 1；缓存驻留及复用断言如预期失败 | d4-baseline.log |
| test_save_cache_handoff，修改后 | 31检查/0失败，exit 0 | d4-post.log |
| test_background_save | 234检查/0失败，exit 0 | d4-background.log |
| test_campaign_store | 290检查/0失败，exit 0 | d4-store.log |
| test_save_scaling | failures=0，exit 0 | d4-scaling.log |

新增专项覆盖独占交接、同历史对象复用、追加、撤销、分叉、换关、错误身份/坏命令/状态不匹配拒绝及修正后重试、重开释放；后台原测试覆盖深拷贝隔离、合并队列、唯一写入者、切关屏障、写盘失败pending与重试。所有日志均有`ERROR: Failed to read the root certificate store.`（引擎系统证书环境错误），未见SCRIPT ERROR或其他ERROR；不将日志描述为零错误。

1000步合法往返历史、后台join完成后一次同历史同步保存：修改前250.129 ms，修改后63.054 ms。仅本机单样本、包含序列化和写盘，不是FPS、稳定性能保证或完整UI返回/退出计时。修改后对象身份断言通过，证明不重新建立完整验证缓存；仍需扫描公共命令前缀和序列化，不宣称O(1)。

## 交接与限制

仅变更background_session_save.gd、test_background_save.gd，并新增本文件和test_save_cache_handoff.gd；未派Agent、未Git提交，未修改公共文件。未运行大套、GUI、独立导出或干净源码复现，由主Agent最终0.5.3集成执行。账户额度工具本Agent读取失败，采用单切片；主Agent随后报告5h剩10%/周70%。恢复入口：审阅上述四文件，执行三个局部存档入口与新增专项，再进入最终构建。

D4主Agent最终集成：静态diff核对独占移交仅在Thread.start前与join后，启动失败先清线程再回滚，原_validate_save_incrementally不变；空历史仍释放，未修改数据协议。handoff-clean提升隔离进程31/0、后台234/0、存档290/0、伸缩0失败，exit0且日志无ERROR/SCRIPT ERROR；修复前后性能只用原同环境单样本，不把提升重跑49.687ms与旧值直接作倍速比较。线程启动失败只静态证据，仍待实测。实现Agent已关闭。
