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
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/spring_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	app._open_height_demo("spring_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "spring demo menu route loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var page: Control = app._game
	var session: RefCounted = page._session
	var initial: String = Rules.fingerprint(session.state)
	check(page._board._spring_display.get_child_count() == 1, "spring visible in voxel scene")
	await _capture("initial")
	await Harness.interact(self, page, "U")
	check(page._modal == "action" and Rules.fingerprint(session.state) == initial, "E opens read-only launch preview")
	check(page._board._entities["boxes:box_1"].position == Vector3(6.5, 0.5, 2.5), "preview shows exact landing")
	await _capture("preview")
	await Harness.press(self, KEY_ESCAPE)
	check(Rules.fingerprint(session.state) == initial and page._board._entities["boxes:box_1"].position == Vector3(2.5, 0.5, 2.5), "cancel restores cargo and no counters")
	await Harness.command(self, page, {"type": "spring", "direction": "U"})
	check(session.state.boxes.box_1 == Vector3i(6, 2, 0) and session.state.action_count == 1 and session.state.push_count == 0, "confirm exactly one launch transaction")
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(session.state) == initial, "launch undo full state")
	await Harness.command(self, page, {"type": "spring", "direction": "U"})
	for direction: String in "DDRRRRRRUUUULD":
		await Harness.command(self, page, {"type": "move", "direction": direction})
	check(session.state.completed and not session.state.failed, "cross gap then route actor and push goal")
	await _capture("completed")
	await Harness.press(self, KEY_ENTER)
	check(app._page_name == "menu" and app._store.profile.completed.is_empty() and not app._store.has_resume(), "demo does not alter campaign")
	app.queue_free()
	await process_frame
	print("SPRING_UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/spring-" + label + ("-min" if OS.get_cmdline_user_args().has("--minimum") else "") + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SPRING UI FAIL: " + message)
