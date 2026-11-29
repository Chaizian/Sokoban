# ADR-0008 后台自动保存与同步屏障

状态：已采用，有限性能/功能验证及113入口分批回归完成；全场景性能仍待测。日期：2026-11-29。关联：长局卡顿、恢复/退出/坏档保护。

## 问题与选择

前一轮增量重放消除了每次从零重算，但主线程仍承担新后缀规则验证、全历史JSON、备份校验与同步写盘。600步历史在真实GPU调试窗口的同步调用为40～148ms。采用单个低优先级线程承担整个保存校验/写入事务，主线程仅复制不可变快照并在完成后收取结果。

没有采用多个并发写入线程（同一resume路径会互相覆盖），也不截断撤销/跳过状态见证校验。不是把活跃GameSession交给线程。

## 所有权与时序

- AppRoot持有BackgroundSessionSave；工作线程独占一个Store，它有独立深拷贝的目录定义、状态、命令和增量校验缓存；不访问Node/UI/渲染资源。
- 活跃任务上限1、待处理快照上限1。忙时新提交覆盖尚未执行的旧快照，已开始事务正常完成；待处理最新快照随后执行。
- Thread.start以低优先级启动；主线程poll只在is_alive=false后wait_to_finish，join后才读取worker的_resume/_pending。正常退出/切关会finish所有任务，再同步保存最新局面。
- Store安装对协调器的WeakRef屏障。save_session、record_complete、clear_resume、save_settings、load_all、restore_session和flush_pending等同步入口先等待后台任务；worker Store没有该屏障，不会自锁。owner和协调器不形成强引用环。
- 同步新保存成功确认丢弃旧失败队列，防止旧恢复槽回写。失败的纯数据快照保留在owner._pending，并通过既有警告/重试入口反馈。重试成功同时更新磁盘与owner._resume。
- AppRoot._exit_tree显式finish；协调器析构仅兜底join活动线程，不在引用计数归零后调用自己的脚本方法。不能把析构当正常保存入口；系统强杀或断电不保证最后尚未提交的输入已保存。

```mermaid
sequenceDiagram
    participant UI as AppRoot主线程
    participant Q as 保存协调器
    participant W as 独立Store/工作线程
    UI->>Q: 深拷贝最新会话快照
    Q->>W: 启动一个低优先级事务
    UI->>UI: 继续输入与渲染
    W->>W: 公共规则增量验证与原子保存
    UI->>Q: poll
    Q->>W: 完成后join
    Q->>UI: 移交恢复槽或失败脏快照
    UI->>Q: 切关/关闭时finish
    UI->>UI: 同步保存尚未提交的最后动作
```

## 兼容与限制

存档协议/关卡/撤销语义不变；不清理个人存档。UI只显示已完成保存的结果，不把“提交线程成功”当“落盘成功”。菜单、通关或退出的同步屏障仍可能等待长校验；本轮目标是去掉正常游玩自动保存造成的帧尖峰，不承诺所有加载/退出都在一帧内结束。

[Godot线程安全说明](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html)要求避免并发修改共享容器/Resource；本实现以隔离所有权和join交接满足约束。[Thread文档](https://docs.godotengine.org/en/stable/classes/class_thread.html)要求销毁前wait_to_finish，is_alive用于非阻塞判断。本项目保留默认线程安全检查，不关闭引擎保护。

测量和失败修复证据见../verification/background-save.md。
