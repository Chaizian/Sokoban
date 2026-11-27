extends SceneTree
const App = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Harness.isolate_window(self)
	create_timer(40).timeout.connect(func() -> void: quit(2))
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/ice_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	app._open_height_demo("ice_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "ice menu route loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var page: Control = app._game
	var session: RefCounted = page._session
	var initial: String = Rules.fingerprint(session.state)
	check(page._board._spring_display.get_child_count() == 3, "ice overlays visible")
	await _capture("initial")
	await Harness.command(self, page, {"type": "move", "direction": "R"})
	check(session.state.boxes.box_1 == Vector3i(5, 3, 0) and session.state.boxes.box_2 == Vector3i(6, 3, 0), "box slides until stopper, not goal itself")
	check(session.state.action_count == 1 and session.state.push_count == 1 and session.state.move_count == 1, "slide counts once")
	var stopped: String = Rules.fingerprint(session.state)
	await Harness.command(self, page, {"type": "move", "direction": "R"})
	check(session.state.actors.actor_1 == Vector3i(4, 3, 0) and session.state.boxes.box_1 == Vector3i(5, 3, 0), "actor slides without pushing blocker automatically")
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(session.state) == stopped, "actor slide whole undo")
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(session.state) == initial, "cargo slide whole undo")
	await Harness.command(self, page, {"type": "move", "direction": "R"})
	await _capture("stopped")
	for direction: String in "URRRRD":
		await Harness.command(self, page, {"type": "move", "direction": direction})
	check(session.state.completed and session.state.boxes.box_2 == Vector3i(6, 4, 0), "deliver stopper after first cargo parked")
	await _capture("completed")
	await Harness.press(self, KEY_ENTER)
	check(app._page_name == "menu" and app._store.profile.completed.is_empty() and not app._store.has_resume(), "ice demo isolates progress")
	app.queue_free()
	await process_frame
	print("ICE_UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/ice-" + label + ("-min" if OS.get_cmdline_user_args().has("--minimum") else "") + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ICE UI FAIL: " + message)
