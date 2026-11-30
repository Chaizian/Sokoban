extends SceneTree
## ASYNC-SAVE-TEST：独立user://子目录；整体10秒期限，外部运行器也应设10秒硬超时。
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Saver = preload("res://scripts/services/background_session_save.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const CATALOG: String = "res://tests/fixtures/catalog_chapter01.json"
var _checks: int = 0
var _failures: int = 0
var _deadline: int
var _root: String

class SlowStore extends "res://scripts/services/campaign_store.gd":
	# 仅工作线程写入；主线程必须join后才能检查calls。
	var calls: Array[Dictionary] = []
	func save_session(index: int, session: RefCounted) -> Dictionary:
		OS.delay_msec(80)
		calls.append({"index": index, "commands": session.commands.duplicate(true)})
		return super.save_session(index, session)

func _initialize() -> void:
	_deadline = Time.get_ticks_msec() + 10000
	_root = ProjectSettings.globalize_path("user://async_save_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)

func _fresh(name: String) -> RefCounted:
	var store := Store.new(_root.path_join(name), CATALOG)
	_check(store.load_all().ok and store.entries.size() == 3, "加载隔离Store：" + name)
	return store

func _session(store: RefCounted, index: int = 0) -> RefCounted:
	var session := Session.new()
	session.configure(store.entries[index].definition)
	return session

func _saver(store: RefCounted) -> RefCounted:
	# 构造器接收已经加载的owner；替身仍为独立Store，不加载或访问Node。
	var saver := Saver.new(store)
	var worker := SlowStore.new(store._directory, store._catalog_path)
	worker.entries.assign(store.entries.duplicate(true))
	saver._worker = worker
	_check(saver._worker != store, "线程不使用owner Store")
	_check(not saver.is_busy() and not saver.poll().changed, "空闲poll无变化")
	return saver

func _move(session: RefCounted, direction: String) -> void:
	_check(session.perform({"type": "move", "direction": direction}).accepted, "样本动作：" + direction)

func _drain(saver: RefCounted, expect_ok: bool = true) -> void:
	var changes: int = 0
	while saver.is_busy():
		if Time.get_ticks_msec() >= _deadline:
			printerr("FAIL: BackgroundSave 10s deadline")
			quit(2)
			return
		var result: Dictionary = saver.poll()
		if result.changed:
			changes += 1
			_check(result.ok == expect_ok, "poll完成状态符合预期：" + str(result.error))
			_check(result.ok or not str(result.error).is_empty(), "失败带明确错误")
		await process_frame
	_check(changes > 0, "poll观察到线程完成")
	_check(not saver.poll().changed, "完成事件不重复")

func _assert_saved(store: RefCounted, session: RefCounted, index: int = 0) -> void:
	var reader := Store.new(store._directory, CATALOG)
	_check(reader.load_all().ok, "磁盘重新加载")
	for source: RefCounted in [store, reader]:
		var restored: Dictionary = source.restore_session()
		_check(restored.ok, "owner及磁盘均可恢复：%s owner=%s error=%s" % [store._directory, source == store, restored.get("error", "")])
		if restored.ok:
			_check(restored.index == index, "恢复关卡身份")
			_check(restored.session.commands == session.commands, "恢复精确命令分支")
			_check(Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "恢复完整状态及计数")
			_check(restored.session.used_hint == session.used_hint, "恢复提示标记")

func _run() -> void:
	await _isolation()
	await _coalescing_and_branch()
	await _barriers()
	await _failure_retry()
	print("BackgroundSave: %d checks, %d failures; fixtures: %s" % [_checks, _failures, _root])
	quit(0 if _failures == 0 else 1)

func _isolation() -> void:
	var store: RefCounted = _fresh("isolation")
	var live: RefCounted = _session(store)
	_move(live, "U")
	live.used_hint = true
	var expected := Session.new()
	expected.configure(live.definition)
	_move(expected, "U")
	expected.used_hint = true
	var saver: RefCounted = _saver(store)
	_check(saver.submit(0, live).ok and saver.is_busy(), "提交启动工作")
	_move(live, "D")
	# 深层定义、状态、命令和标记均在提交后改变。
	live.definition.actors[0].position[0] = 1
	live.commands[0].direction = "L"
	live.state.actors[live.state.active_actor_id] = Vector3i(1, 1, 0)
	live.used_hint = false
	await _drain(saver)
	_assert_saved(store, expected)
	_check(saver.finish().ok, "空闲finish成功")

func _coalescing_and_branch() -> void:
	var store: RefCounted = _fresh("coalescing")
	var live: RefCounted = _session(store)
	var saver: RefCounted = _saver(store)
	_check(saver.submit(0, live).ok, "提交首快照")
	for i: int in range(12):
		_move(live, "U" if i % 2 == 0 else "D")
		_check(saver.submit(0, live).ok, "忙时提交")
		# 容量约束需要检查单槽；不在工作线程运行时读取worker数据。
		_check(saver._queued.size() == 2 and saver._queued.has("session") and saver._queued.has("index"), "队列仅一个快照槽")
		_check(saver._queued.session.commands == live.commands, "单槽替换为最新快照")
	await _drain(saver)
	_check(saver._worker.calls.size() == 2, "12次忙时提交仅写首尾两次")
	_assert_saved(store, live)
	_check(live.undo() and live.undo(), "撤销两步")
	_move(live, "L")
	_check(saver.submit(0, live).ok, "提交撤销后分叉")
	await _drain(saver)
	_assert_saved(store, live)
	var restored: Dictionary = store.restore_session()
	if restored.ok:
		_check(restored.session.undo(), "恢复分叉可撤销")
		_check(live.undo(), "预期分叉可撤销")
		_check(Rules.fingerprint(restored.session.state) == Rules.fingerprint(live.state), "分叉历史恢复一致")

func _barriers() -> void:
	var store: RefCounted = _fresh("barriers")
	var live: RefCounted = _session(store)
	var saver: RefCounted = _saver(store)
	_check(saver.submit(0, live).ok, "清槽前活动任务")
	_move(live, "U")
	_check(saver.submit(0, live).ok, "清槽前排队任务")
	_check(store.clear_resume().ok, "屏障后同步清槽")
	_check(not saver.is_busy() and saver._worker.calls.size() == 2, "clear_resume自动排空活动及排队快照")
	saver.acknowledge_sync_save()
	await process_frame
	_check(saver._worker._save_replay == null and saver._worker._resume.get("empty",false), "清槽同步成功后释放空闲worker旧历史")
	_check(not saver.poll().changed and not saver.is_busy() and not store.has_resume(), "清槽后旧任务不复活")
	var reader := Store.new(store._directory, CATALOG)
	_check(reader.load_all().ok and not reader.has_resume(), "磁盘清槽持久化")
	_check(saver.submit(0, live).ok, "切关前活动任务")
	var next: RefCounted = _session(store, 1)
	_check(store.save_session(1, next).ok, "新关同步保存")
	_check(not saver.is_busy(), "save_session自动等待切关屏障")
	saver.acknowledge_sync_save()
	await process_frame
	_check(not saver.poll().changed, "切关后无旧完成事件")
	_assert_saved(store, next, 1)
	_check(saver.submit(1, next).ok, "切关后可继续后台保存")
	await _drain(saver)
	_assert_saved(store, next, 1)
	_check(saver.submit(0, live).ok, "准备非空后台验证历史")
	await _drain(saver)
	_check(store._save_replay != null and not store._save_replay.commands.is_empty(), "join后owner确有旧前缀")
	_check(store.save_session(0, live).ok, "非空历史同步保存")
	saver.acknowledge_sync_save()
	_check(store._save_replay != null and saver._worker._save_replay == null, "非空历史保留owner独占增量缓存")
	live.restart()
	_check(store.save_session(0, live).ok, "重开空历史同步保存")
	saver.acknowledge_sync_save()
	_check(saver._worker._save_replay == null and saver._worker._resume.commands.is_empty(), "有效空命令恢复槽同样释放旧缓存")
	_move(live, "U")
	_check(saver.submit(0, live).ok, "释放后可继续后台保存")
	await _drain(saver)
	_assert_saved(store, live)

func _failure_retry() -> void:
	var store: RefCounted = _fresh("failure_retry")
	var live: RefCounted = _session(store)
	var saver: RefCounted = _saver(store)
	var blocked: String = store._directory.path_join("resume.json.tmp")
	_check(DirAccess.make_dir_absolute(blocked) == OK, "仅隔离目录制造写失败")
	_move(live, "U")
	_check(saver.submit(0, live).ok, "失败路径提交")
	await _drain(saver, false)
	_check(store.has_pending() and store._pending.has("resume"), "失败快照交接owner pending")
	_check(not saver.finish().ok, "finish保留失败结果")
	_check(DirAccess.remove_absolute(blocked) == OK, "仅删除本测试创建的空目录")
	_check(store.flush_pending().ok and not store.has_pending(), "owner重试保留的失败快照")
	_check(saver.finish().ok, "flush自动确认清除旧失败状态")
	_assert_saved(store, live)
	# 再次失败后提交较新状态，验证worker旧pending不会覆盖新快照。
	_check(DirAccess.make_dir_absolute(blocked) == OK, "再次制造隔离故障")
	_check(saver.submit(0, live).ok, "再次提交")
	await _drain(saver, false)
	_check(DirAccess.remove_absolute(blocked) == OK, "恢复写入")
	_move(live, "D")
	_check(saver.submit(0, live).ok, "后台重试最新局面")
	await _drain(saver)
	_check(not store.has_pending(), "后台重试清除owner pending")
	_assert_saved(store, live)
