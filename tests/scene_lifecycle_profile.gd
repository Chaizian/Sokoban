extends SceneTree
## PERF-LIFECYCLE-001：可选图形生命周期诊断，须与其他GPU测试串行运行。
## --script res://tests/scene_lifecycle_profile.gd -- --rounds=8
## 120秒主循环看门狗不能抢占引擎/驱动/同步join阻塞；调用方仍须设进程超时。
## 有限轮采样及功能断言不构成无泄漏证明，也不承诺FPS/内存达标。
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")

var _app: Control
var _rounds: int = 8
var _started: int = 0
var _output: String
var _finished: bool = false
var _checks: int = 0
var _failures: Array[String] = []
var _report: Dictionary = {}

func _initialize() -> void:
	_started = Time.get_ticks_msec()
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(label)
		printerr("LIFECYCLE FAIL: ", label)

func _settle() -> void:
	# process_frame恢复点在节点process之前；多帧加实际绘制屏障使延迟释放完成。
	for frame: int in range(4):
		await process_frame
		await RenderingServer.frame_post_draw

func _sample(round_index: int, stage: String) -> void:
	var metrics: Dictionary = {}
	# 只查询本引擎公开的常量，缺失指标不伪造为0。
	for metric: String in ClassDB.class_get_integer_constant_list("Performance"):
		if metric.begins_with("OBJECT_") or metric.begins_with("MEMORY_") or metric.begins_with("RENDER_"):
			metrics[metric] = Performance.get_monitor(ClassDB.class_get_integer_constant("Performance", metric))
	var sample: Dictionary = {
		"round": round_index, "stage": stage,
		"elapsed_ms": Time.get_ticks_msec() - _started,
		"tree_nodes": get_node_count(),
		"orphan_nodes": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"static_memory_bytes": OS.get_static_memory_usage(), "performance": metrics}
	_report.samples.append(sample)
	print("LIFECYCLE_SAMPLE ", JSON.stringify(sample))

func _verify_disk(directory: String, catalog: String, expected: Dictionary) -> void:
	# 独立Store冷读；不把恢复Session留在采样循环的强引用中。
	var reader := Store.new(directory, catalog)
	var loaded: Dictionary = reader.load_all()
	_check(loaded.ok, "cold load " + directory)
	if not loaded.ok: return
	var restored: Dictionary = reader.restore_session()
	_check(restored.ok, "cold restore " + directory)
	if restored.ok:
		_check(restored.session.definition.id == expected.id, "saved level identity")
		_check(Codec.canonical(restored.session.commands) == expected.commands, "all commands persisted")
		_check(restored.session.history.size() == expected.history, "undo history reconstructed")
		_check(Rules.fingerprint(restored.session.state) == expected.hash, "saved full state")
	# reader/restore局部变量在函数返回时释放，避免污染后续弱引用断言。

func _visit_level(index: int, exercise_history: bool) -> void:
	_app._open_level(index)
	await _settle()
	_check(_app._page_name == "game" and _app._active_index == index and is_instance_valid(_app._game), "game entry %d" % index)
	if _app._active_session == null: return
	var session_ref: WeakRef = weakref(_app._active_session)
	var page_ref: WeakRef = weakref(_app._game)
	if exercise_history:
		# 与long_session_soak相同的首关往返；短历史专门验证退出没有静默丢操作。
		for direction: String in ["U", "D"]:
			_app._game._attempt({"type": "move", "direction": direction})
			await _settle()
		_check(_app._active_session.commands.size() == 2, "first level short history")
	var expected: Dictionary = {
		"id": _app._active_session.definition.id,
		"commands": Codec.canonical(_app._active_session.commands),
		"history": _app._active_session.history.size(),
		"hash": Rules.fingerprint(_app._active_session.state)}
	var directory: String = _app._store._directory
	var catalog: String = _app._store._catalog_path
	var worker: RefCounted = _app._background_save
	_app._save_in_background()
	# 故意不提前finish；让真实菜单导航的保存屏障负责join和最新快照落盘。
	_app._game.navigation_requested.emit("menu")
	await _settle()
	_check(_app._page_name == "menu" and _app._active_session == null and _app._game == null, "menu clears active session")
	_check(not worker.is_busy() and worker._thread == null and worker._queued.is_empty(), "navigation joins save thread and drains queue")
	_check(not _app._store.has_pending() and _app._warning.is_empty(), "navigation save succeeded")
	_verify_disk(directory, catalog, expected)
	worker = null
	await _settle()
	_check(page_ref.get_ref() == null, "old GamePage freed")
	_check(session_ref.get_ref() == null, "old active Session released")

func _visit_editor() -> void:
	_app._open_editor()
	await _settle()
	_check(_app._page_name == "editor" and is_instance_valid(_app._editor), "editor entry")
	if not is_instance_valid(_app._editor): return
	var editor_ref: WeakRef = weakref(_app._editor)
	var draft: String = Codec.canonical(_app._editor.document.export_definition())
	_check(_app._editor.document.set_title("生命周期采样").ok, "light draft edit")
	_check(_app._editor.document.undo(), "draft undo")
	_app._editor._refresh()
	_check(Codec.canonical(_app._editor.document.export_definition()) == draft, "original draft restored")
	# 新建默认草稿本来未保存：仅写隔离目录，通过真实退出路径而非绕过确认。
	_app._editor._save_draft()
	_check(not _app._editor.document.is_dirty(), "isolated draft saved before exit")
	_app._editor.request_exit("menu")
	await _settle()
	_check(_app._page_name == "menu" and _app._editor == null, "editor returns to menu")
	_check(editor_ref.get_ref() == null, "old editor freed")

func _cycle(round_index: int) -> void:
	for index: int in [0, 7, 16]:
		await _visit_level(index, index == 0)
		_sample(round_index, "main_%d_return" % index)
	_app._enter_classic()
	await _settle()
	_check(_app._classic_mode and _app._page_name == "classic_select", "classic directory entry")
	# 玩家显示第85关，对应零基索引84。
	await _visit_level(84, false)
	_check(not _app._classic_mode and _app._store == _app._main_store, "classic returns to main store")
	_sample(round_index, "classic_85_return")
	await _visit_editor()
	_sample(round_index, "editor_return")

func _write_report(status: String) -> bool:
	_report["status"] = status
	_report["checks"] = _checks
	_report["failures"] = _failures
	_report["elapsed_ms"] = Time.get_ticks_msec() - _started
	var file := FileAccess.open(_output, FileAccess.WRITE)
	if file == null:
		printerr("LIFECYCLE output open failed: ", FileAccess.get_open_error())
		return false
	file.store_string(JSON.stringify(_report, "\t"))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	return error == OK

func _timeout() -> void:
	if _finished: return
	_finished = true
	_check(false, "120 second watchdog; incomplete run")
	_write_report("timeout_incomplete")
	printerr("LIFECYCLE TIMEOUT output=", _output)
	quit(2)

func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--rounds="):
			var value: String = arg.trim_prefix("--rounds=")
			if not value.is_valid_int() or int(value) < 1 or int(value) > 10:
				printerr("LIFECYCLE --rounds must be 1..10")
				quit(2)
				return
			_rounds = int(value)
	var namespace_path: String = ProjectSettings.globalize_path("res://../.dev-logs/lifecycle_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(namespace_path) != OK:
		printerr("LIFECYCLE cannot create isolated output directory")
		quit(2)
		return
	_output = namespace_path.path_join("scene-lifecycle.json")
	_report = {"task": "PERF-LIFECYCLE-001", "engine": Engine.get_version_info(),
		"display": DisplayServer.get_name(), "rounds_requested": _rounds, "rounds_completed": 0,
		"samples": [], "save_directory": namespace_path.path_join("saves"),
		"limitations": "Finite diagnostic, NOT proof of no leaks. Static memory is Godot allocation accounting, not process RSS/VRAM. Caches and delayed driver reclamation may affect trends. No FPS or memory pass threshold. Watchdog cannot preempt synchronous engine/driver/IO stalls; use an external process timeout."}
	create_timer(maxf(0.001, 120.0 - (Time.get_ticks_msec() - _started) / 1000.0)).timeout.connect(_timeout)
	if DisplayServer.get_name() == "headless":
		_check(false, "requires graphical renderer; headless sampling unsupported")
		_write_report("unsupported")
		quit(2)
		return
	Harness.isolate_window(self)
	root.size = Vector2i(1280, 720)
	_app = App.instantiate()
	_app.save_directory = namespace_path.path_join("saves")
	root.add_child(_app)
	await _settle()
	_check(_app._store.save_settings({"free_select": true}).ok, "isolated free select setup")
	# 完整路径预热后才建立对比基线；预热也执行正确性断言。
	await _cycle(-1)
	_sample(-1, "warm_baseline")
	for round_index: int in range(_rounds):
		await _cycle(round_index)
		_report.rounds_completed = round_index + 1
		if not _write_report("running"): _check(false, "checkpoint JSON write")
		if not _failures.is_empty(): break
	_check(_app._persist_active(), "final save barrier")
	_check(not _app._background_save.is_busy(), "final save worker idle")
	var app_ref: WeakRef = weakref(_app)
	_app.queue_free()
	_app = null
	await _settle()
	_check(app_ref.get_ref() == null, "AppRoot freed")
	_sample(_report.rounds_completed, "app_freed")
	_finished = true
	var written: bool = _write_report("correctness_passed_not_leak_proof" if _failures.is_empty() else "failed")
	print("LIFECYCLE checks=", _checks, " failures=", _failures.size(), " output=", _output)
	quit(0 if written and _failures.is_empty() else 1)
