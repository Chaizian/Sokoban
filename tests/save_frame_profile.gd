extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(45).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	OS.low_processor_usage_mode_sleep_usec=0
	var background: bool = OS.get_cmdline_user_args().has("--background")
	var app: Control = App.instantiate()
	app.save_directory="user://frame_save_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	app._open_level(0)
	await process_frame
	var session: RefCounted = app._active_session
	for i: int in range(600):
		if not session.perform({"type":"move","direction":"U" if i%2==0 else "D"}).accepted: failures+=1
	app._game._refresh()
	app._save_timer.stop()
	for i: int in range(30): await process_frame
	var samples: Array = []
	for repeat: int in range(3):
		var frames: Array[float] = []
		var dispatch_ms: float = 0
		var frame: int = 0
		while frame < 90 or (background and app._background_save.is_busy()):
			var start: int = Time.get_ticks_usec()
			if frame==10:
				if background: app._save_in_background()
				else: app._persist_active()
				dispatch_ms=(Time.get_ticks_usec()-start)/1000.0
			await process_frame
			frames.append((Time.get_ticks_usec()-start)/1000.0)
			frame+=1
		frames.sort()
		samples.append({"frames":frames.size(),"dispatch_ms":dispatch_ms,"average_frame_ms":frames.reduce(func(a: float,b: float) -> float:return a+b,0.0)/frames.size(),"p95_frame_ms":frames[int(frames.size()*0.95)],"max_frame_ms":frames[-1]})
		if not session.perform({"type":"move","direction":"U"}).accepted: failures+=1
		if not session.perform({"type":"move","direction":"D"}).accepted: failures+=1
	# 切关/退出屏障：最新两步也必须进入恢复槽。
	if not app._persist_active(): failures+=1
	var restored: Dictionary = app._store.restore_session()
	if not restored.ok or restored.session.commands.size()!=606: failures+=1
	app.queue_free()
	await process_frame
	print("SAVE_FRAME_PROFILE background=",background," samples=",JSON.stringify(samples)," failures=",failures)
	quit(1 if failures else 0)
