extends SceneTree
## NATIVE-CLOSE-001：由外部runner发送真实WM_CLOSE，本脚本不调用退出回调。
## -- --directory=<独立绝对目录> --token=<随机标识> [--verify]
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const COUNTERS: Array[String] = ["action_count", "move_count", "push_count", "pull_count", "item_use_count"]
var _directory: String
var _token: String
var _app: Control

func _initialize() -> void:
	_run.call_deferred()

func _write(name: String, data: Dictionary) -> bool:
	var path: String = _directory.path_join(name)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(path + ".tmp", path) == OK

func _counters(state: Dictionary) -> Dictionary:
	var values: Dictionary = {}
	for key: String in COUNTERS: values[key] = int(state[key])
	return values

func _fail(message: String) -> void:
	printerr("NATIVE_CLOSE_FIXTURE FAIL: ", message)
	_write("fixture-error.json", {"ok": false, "error": message, "pid": OS.get_process_id()})
	quit(1)

func _verify() -> void:
	var ready: Variant = JSON.parse_string(FileAccess.get_file_as_string(_directory.path_join("ready.json")))
	if not ready is Dictionary or ready.get("token", "") != _token:
		_fail("invalid ready handshake")
		return
	var reader := Store.new(_directory.path_join("saves"))
	var checks: Dictionary = {"load": reader.load_all().ok}
	var restored: Dictionary = reader.restore_session()
	checks["restore"] = restored.ok
	if restored.ok:
		var session: RefCounted = restored.session
		checks["level"] = session.definition.id == ready.level_id
		checks["commands_count"] = session.commands.size() == 20 and ready.commands_count == 20
		checks["commands_exact"] = Codec.canonical(session.commands) == ready.commands_canonical
		checks["history_count"] = session.history.size() == 20
		checks["latest_hash"] = Rules.fingerprint(session.state) == ready.latest_hash
		checks["latest_counters"] = Codec.canonical(_counters(session.state)) == Codec.canonical(_counters(ready.latest_counters))
		var undos: int = 0
		while undos < 20 and session.undo(): undos += 1
		checks["undo_all"] = undos == 20 and session.commands.is_empty() and session.history.is_empty()
		checks["original_hash"] = Rules.fingerprint(session.state) == ready.original_hash
		checks["original_counters"] = Codec.canonical(_counters(session.state)) == Codec.canonical(_counters(ready.original_counters))
	var ok: bool = true
	for value: Variant in checks.values(): ok = ok and bool(value)
	var written: bool = _write("verify.json", {"ok": ok, "checks": checks, "pid": OS.get_process_id(), "token": _token})
	print("NATIVE_CLOSE_VERIFY ", JSON.stringify(checks))
	quit(0 if ok and written else 1)

func _run() -> void:
	var verify: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--directory="): _directory = arg.trim_prefix("--directory=")
		elif arg.begins_with("--token="): _token = arg.trim_prefix("--token=")
		elif arg == "--verify": verify = true
	# 只允许工作区工程外.dev-logs内的隔离目录，不接受user://或任意玩家路径。
	var allowed: String = ProjectSettings.globalize_path("res://../.dev-logs").simplify_path().replace("\\", "/") + "/"
	_directory = _directory.simplify_path().replace("\\", "/")
	if not _directory.begins_with(allowed) or _token.is_empty() or not DirAccess.dir_exists_absolute(_directory):
		printerr("NATIVE_CLOSE_FIXTURE requires existing isolated .dev-logs directory and token")
		quit(2)
		return
	create_timer(120).timeout.connect(func() -> void: _fail("fixture watchdog expired; native close not completed"))
	if verify:
		_verify()
		return
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
		_fail("fixture requires Windows graphical window")
		return
	Harness.isolate_window(self)
	root.title = "NATIVE-CLOSE-001-" + _token
	_app = App.instantiate()
	_app.save_directory = _directory.path_join("saves")
	root.add_child(_app)
	await process_frame
	_app._open_level(0)
	await process_frame
	if _app._active_session == null or _app._page_name != "game":
		_fail("first level did not open")
		return
	_app._save_timer.stop()
	var original_hash: String = Rules.fingerprint(_app._active_session.state)
	var original_counters: Dictionary = _counters(_app._active_session.state)
	var disk_before: String = FileAccess.get_file_as_string(_app.save_directory.path_join("resume.json"))
	# 同一主循环内完成20个合法公共命令；每次UI通知后立即停自动保存。
	for turn: int in range(20):
		var result: Dictionary = _app._active_session.perform({"type": "move", "direction": "U" if turn % 2 == 0 else "D"})
		if not result.accepted:
			_fail("legal U/D rejected at %d" % turn)
			return
		_app._game.session_updated.emit(_app._active_session)
		_app._save_timer.stop()
	_app._game._refresh()
	for frame: int in range(3): await process_frame
	if _app._background_save.is_busy() or not _app._save_timer.is_stopped() or disk_before.is_empty() or FileAccess.get_file_as_string(_app.save_directory.path_join("resume.json")) != disk_before:
		_fail("pre-close disk changed or autosave still active")
		return
	var baseline := Store.new(_app.save_directory)
	var loaded: Dictionary = baseline.load_all()
	var restored: Dictionary = baseline.restore_session()
	if not loaded.ok or not restored.ok or not restored.session.commands.is_empty() or Rules.fingerprint(restored.session.state) != original_hash:
		_fail("disk baseline was not the initial zero-command state")
		return
	var handshake: Dictionary = {"token": _token, "pid": OS.get_process_id(), "window_title": root.title,
		"engine": Engine.get_version_info(),
		"level_id": _app._active_session.definition.id, "commands_count": _app._active_session.commands.size(),
		"commands_canonical": Codec.canonical(_app._active_session.commands),
		"original_hash": original_hash, "latest_hash": Rules.fingerprint(_app._active_session.state),
		"original_counters": original_counters, "latest_counters": _counters(_app._active_session.state),
		"disk_commands_before_close": 0, "autosave_stopped": true, "background_idle": true}
	if not _write("ready.json", handshake):
		_fail("ready handshake write failed")
		return
	print("NATIVE_CLOSE_READY pid=", OS.get_process_id())
	# 保持真实窗口与App运行，退出只能由外部WM_CLOSE或超时失败触发。
