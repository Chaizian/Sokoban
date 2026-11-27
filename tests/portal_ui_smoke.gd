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
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/portal_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	app._open_height_demo("portal_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "portal menu route loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var page: Control = app._game
	var session: RefCounted = page._session
	var initial: String = Rules.fingerprint(session.state)
	check(page._board._spring_display.get_child_count() == 2, "paired portals visible")
	await _capture("initial")
	await Harness.command(self, page, {"type": "move", "direction": "R"})
	check(Rules.fingerprint(session.state) == initial and session.commands.is_empty(), "occupied exit rejects entire pushed move")
	for direction: String in "URRRRR":
		await Harness.command(self, page, {"type": "move", "direction": direction})
	check(session.state.boxes.box_2 == Vector3i(7, 2, 0) and session.state.actors.actor_1 == Vector3i(3, 3, 0), "clear exit and actor transits once")
	check(session.state.action_count == 6, "teleport adds no extra turn")
	var cleared: String = Rules.fingerprint(session.state)
	await Harness.press(self, KEY_Z)
	check(session.state.boxes.box_2 == Vector3i(6, 2, 0) and session.state.actors.actor_1 == Vector3i(5, 2, 0), "undo restores box push and actor transit together")
	await Harness.command(self, page, {"type": "move", "direction": "R"})
	check(Rules.fingerprint(session.state) == cleared, "deterministic replay")
	for direction: String in "ULLDR":
		await Harness.command(self, page, {"type": "move", "direction": direction})
	check(session.state.boxes.box_1 == Vector3i(6, 2, 0) and session.state.actors.actor_1 == Vector3i(2, 3, 0), "cargo transits once without bouncing")
	await _capture("cargo")
	for direction: String in "UURRRRD":
		await Harness.command(self, page, {"type": "move", "direction": direction})
	check(session.state.completed and not session.state.failed, "retrieve transit cargo from correct pushing side")
	await _capture("completed")
	await Harness.press(self, KEY_ENTER)
	check(app._page_name == "menu" and app._store.profile.completed.is_empty() and not app._store.has_resume(), "portal demo isolated")
	app.queue_free()
	await process_frame
	print("PORTAL_UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/portal-" + label + ("-min" if OS.get_cmdline_user_args().has("--minimum") else "") + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PORTAL UI FAIL: " + message)
