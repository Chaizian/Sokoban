extends SceneTree
## 可选长局压力：公共命令造长历史，测保存窗口；不冒充一万次真人输入或全游戏FPS。
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("LONG_SOAK FAIL: ",label)
func run() -> void:
	create_timer(180).timeout.connect(func() -> void: printerr("LONG_SOAK TIMEOUT"); quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var app: Control = App.instantiate()
	app.save_directory = "user://long_soak_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	app._open_level(0)
	await process_frame
	app._save_timer.stop()
	var session: RefCounted = app._active_session
	var initial: String = Rules.fingerprint(session.state)
	var baseline_memory: int = OS.get_static_memory_usage()
	var samples: Array[Dictionary] = []
	for total: int in [1000,5000,10000]:
		var move_start: int = Time.get_ticks_usec()
		while session.commands.size() < total:
			var count: int = session.commands.size()
			var result: Dictionary = session.perform({"type":"move","direction":"U" if count%2==0 else "D"})
			if not result.accepted:
				check(false,"legal loop rejected at %d: %s" % [count,result.get("reason","")])
				app.queue_free()
				await process_frame
				quit(1)
				return
			if count%128==0: await process_frame
		check(session.history.size()==total and session.state.move_count==total,"complete history %d" % total)
		var build_ms: float = (Time.get_ticks_usec()-move_start)/1000.0
		app._game._refresh()
		app._save_timer.stop()
		for frame: int in range(20): await process_frame
		var frames: Array[float] = []
		var dispatch_ms: float = 0.0
		var save_start: int = Time.get_ticks_usec()
		while app._background_save.is_busy() or frames.size()<60:
			var start: int = Time.get_ticks_usec()
			if frames.is_empty():
				app._save_in_background()
				dispatch_ms = (Time.get_ticks_usec()-start)/1000.0
			await process_frame
			frames.append((Time.get_ticks_usec()-start)/1000.0)
		frames.sort()
		var sample: Dictionary = {"moves":total,"build_ms":build_ms,"dispatch_ms":dispatch_ms,"save_window_ms":(Time.get_ticks_usec()-save_start)/1000.0,"sample_frames":frames.size(),"p95_frame_ms":frames[int(frames.size()*0.95)],"max_frame_ms":frames[-1],"engine_memory_bytes":OS.get_static_memory_usage()}
		samples.append(sample)
		print("LONG_SOAK_SAMPLE ",JSON.stringify(sample))
		check(app._warning.is_empty() and not app._store.has_pending(),"background save succeeds %d" % total)
	var full: String = Rules.fingerprint(session.state)
	var rejected: Dictionary = session.perform({"type":"move","direction":"U"})
	check(not rejected.accepted and rejected.reason=="history_full" and Rules.fingerprint(session.state)==full and session.commands.size()==Session.MAX_HISTORY,"history cap atomic")
	app._game._attempt({"type":"move","direction":"U"})
	check(app._game._status.text.contains("上限") and Rules.fingerprint(session.state)==full,"history cap explained in UI")
	var summary_start: int = Time.get_ticks_usec()
	check(app._store.resume_summary().ok,"long resume summary validated")
	var summary_first_ms: float = (Time.get_ticks_usec()-summary_start)/1000.0
	var summary_hot_ms: Array[float] = []
	for repeat: int in range(3):
		summary_start = Time.get_ticks_usec()
		check(app._store.resume_summary().ok,"long summary hot read")
		summary_hot_ms.append((Time.get_ticks_usec()-summary_start)/1000.0)
	check(Rules.fingerprint(session.state)==full,"summary leaves live state unchanged")
	print("LONG_SOAK_SUMMARY first_ms=",summary_first_ms," hot_ms=",JSON.stringify(summary_hot_ms))
	var reader := Store.new(app.save_directory)
	var restore_start: int = Time.get_ticks_usec()
	check(reader.load_all().ok,"fresh store reads disk")
	var restored: Dictionary = reader.restore_session()
	var restore_ms: float = (Time.get_ticks_usec()-restore_start)/1000.0
	check(restored.ok,"cold restore succeeds")
	if restored.ok:
		check(restored.session.commands.size()==10000 and restored.session.history.size()==10000 and Rules.fingerprint(restored.session.state)==full,"cold restore full hash and history")
	var undo_start: int = Time.get_ticks_usec()
	for turn: int in range(10000):
		if not session.undo(): check(false,"undo %d" % turn); break
		if turn%128==0: await process_frame
	var undo_ms: float = (Time.get_ticks_usec()-undo_start)/1000.0
	check(Rules.fingerprint(session.state)==initial and session.commands.is_empty() and session.history.is_empty(),"all 10000 undos restore initial hash")
	check(app._persist_active(),"undone state persists")
	var after_undo: Dictionary = app._store.restore_session()
	check(after_undo.ok and after_undo.session.commands.is_empty() and Rules.fingerprint(after_undo.session.state)==initial,"disk resume after full undo")
	restored.clear()
	reader = null
	after_undo.clear()
	for frame: int in range(3): await process_frame
	print("LONG_SOAK checks=",checks," failures=",failures," cold_restore_ms=",restore_ms," undo_ms=",undo_ms," baseline_memory_bytes=",baseline_memory," after_undo_memory_bytes=",OS.get_static_memory_usage()," samples=",JSON.stringify(samples))
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
