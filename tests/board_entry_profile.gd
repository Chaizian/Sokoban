extends SceneTree
## 可选诊断：新进程首关、热切关与纯视图构建分开；不当作release性能承诺。
const App = preload("res://scenes/main.tscn")
const Board = preload("res://scripts/ui/board_view_3d.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Harness = preload("res://tests/ui_harness.gd")
var failures: int = 0

class TimedApp:
	extends "res://scripts/ui/app_root.gd"
	var save_samples: Array[float] = []
	func _persist_active() -> bool:
		var start: int = Time.get_ticks_usec()
		var ok: bool = super._persist_active()
		save_samples.append((Time.get_ticks_usec()-start)/1000.0)
		return ok

class TimedBoard:
	extends "res://scripts/ui/board_view_3d.gd"
	var timings: Dictionary = {}
	func add_time(stage: String, start: int) -> void:
		timings[stage] = float(timings.get(stage,0.0))+(Time.get_ticks_usec()-start)/1000.0
	func _ready() -> void:
		var start: int = Time.get_ticks_usec()
		super._ready()
		add_time("ready_ms",start)
	func display(definition: Dictionary,state: Dictionary) -> void:
		var start: int = Time.get_ticks_usec()
		super.display(definition,state)
		add_time("display_ms",start)
	func _make_entity(kind: String) -> Node3D:
		var start: int = Time.get_ticks_usec()
		var node: Node3D = super._make_entity(kind)
		add_time("entity_factory_ms",start)
		return node
	func _show_springs(definition: Dictionary,state: Dictionary) -> void:
		var start: int = Time.get_ticks_usec()
		super._show_springs(definition,state)
		add_time("mechanisms_ms",start)
	func _fit_camera() -> void:
		var start: int = Time.get_ticks_usec()
		super._fit_camera()
		add_time("fit_camera_ms",start)

func _initialize() -> void: run.call_deferred()

func pipelines() -> Dictionary:
	var report: Dictionary = {}
	for name: String in ClassDB.class_get_integer_constant_list("Performance"):
		if "PIPELINE_COMPILATIONS" in name:
			report[name] = Performance.get_monitor(ClassDB.class_get_integer_constant("Performance",name))
	return report

func sample_frames(start: int, count: int) -> Dictionary:
	var frames: Array[float] = []
	var last: int = start
	for frame: int in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		frames.append((now-last)/1000.0)
		last = now
	var first: float = frames[0]
	frames.sort()
	return {"first_present_ms":first,"max_frame_ms":frames[-1],"p95_frame_ms":frames[mini(frames.size()-1,int(frames.size()*0.95))],"sampled_frames":frames.size()}

func run() -> void:
	create_timer(120).timeout.connect(func() -> void: printerr("ENTRY_PROFILE TIMEOUT"); quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var start: int = Time.get_ticks_usec()
	var app: Control = App.instantiate()
	app.set_script(TimedApp)
	app.save_directory = "res://../.dev-logs/entry_profile_%d_%d" % [OS.get_process_id(),start]
	root.add_child(app)
	var app_ready_ms: float = (Time.get_ticks_usec()-start)/1000.0
	for frame: int in range(12): await process_frame
	var report: Dictionary = {"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"debug_build":OS.is_debug_build(),"vsync":DisplayServer.window_get_vsync_mode(),"window":[1280,720],"app_ready_ms":app_ready_ms,"samples":[]}
	for index: int in [0,7,16,0]:
		app.save_samples.clear()
		var previous_pipelines: Dictionary = pipelines()
		start = Time.get_ticks_usec()
		app._open_level(index)
		var sync_ms: float = (Time.get_ticks_usec()-start)/1000.0
		var entry: Dictionary = await sample_frames(start,24)
		entry["level_id"] = app._active_session.definition.id
		entry["open_sync_ms"] = sync_ms
		entry["save_call_ms"] = app.save_samples.duplicate()
		entry["pipelines_before"] = previous_pipelines
		entry["pipelines_after"] = pipelines()
		entry["nodes"] = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		entry["static_memory_bytes"] = OS.get_static_memory_usage()
		if index != 0 and app._active_index != index: failures += 1
		report.samples.append(entry)
		# 诊断允许在独立测试存档开启自由选关，不修改游戏解锁规则。
		app._store.save_settings({"free_select":true})
		app._show_menu()
		for frame: int in range(6): await process_frame
	var probes: Array[Dictionary] = []
	for index: int in [0,7,16]:
		var loaded: Dictionary = app._store.entries[index].definition
		start = Time.get_ticks_usec()
		var checked: Dictionary = Loader.validate(loaded)
		var validation_ms: float = (Time.get_ticks_usec()-start)/1000.0
		start = Time.get_ticks_usec()
		var state: Dictionary = Rules.build_initial_state(loaded)
		var initial_state_ms: float = (Time.get_ticks_usec()-start)/1000.0
		var probe := TimedBoard.new()
		root.add_child(probe)
		probe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		probe.display(loaded,state)
		var cpu: Dictionary = probe.timings.duplicate()
		cpu["validation_ms"] = validation_ms
		cpu["initial_state_ms"] = initial_state_ms
		cpu["level_id"] = loaded.id
		if not checked.ok: failures += 1
		probes.append(cpu)
		probe.queue_free()
		await process_frame
	report["warm_cpu_breakdown"] = probes
	app.queue_free()
	await process_frame
	report["failures"] = failures
	var output: String = ProjectSettings.globalize_path("res://../.dev-logs/board-entry-%d.json" % OS.get_process_id())
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file == null: quit(1); return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("BOARD_ENTRY_PROFILE ",JSON.stringify(report)," output=",output)
	quit(1 if failures else 0)
