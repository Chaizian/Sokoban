extends SceneTree
## 可选真实恢复页长历史采样；不计入普通回归，不用平均FPS替代正确性。
const App=preload("res://scenes/main.tscn")
const Harness=preload("res://tests/ui_harness.gd")
const Rules=preload("res://scripts/core/rule_engine.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(180).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	var app: Control=App.instantiate()
	app.save_directory="user://restore_profile_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	app._open_level(0)
	await process_frame
	for step: int in range(10000):
		if not app._active_session.perform({"type":"move","direction":"U" if step%2==0 else "D"}).accepted: quit(1); return
	var expected: String=Rules.fingerprint(app._active_session.state)
	app._show_menu()
	await process_frame
	var start: int=Time.get_ticks_usec()
	app._continue_game()
	var preparation_ms: float=(Time.get_ticks_usec()-start)/1000.0
	var samples: Array[float]=[]
	while app._page_name=="restore":
		var frame_start: int=Time.get_ticks_usec()
		await process_frame
		samples.append((Time.get_ticks_usec()-frame_start)/1000.0)
	var total_ms: float=(Time.get_ticks_usec()-start)/1000.0
	var ok: bool=app._game!=null and Rules.fingerprint(app._active_session.state)==expected and app._active_session.history.size()==10000
	samples.sort()
	print("RESTORE_PROFILE ",JSON.stringify({"ok":ok,"commands":10000,"frames":samples.size(),"preparation_ms":preparation_ms,"total_ms":total_ms,"p95_ms":samples[int(samples.size()*0.95)] if not samples.is_empty() else 0,"max_ms":samples[-1] if not samples.is_empty() else 0,"vsync":DisplayServer.window_get_vsync_mode()}))
	app.queue_free()
	await process_frame
	quit(0 if ok else 1)
