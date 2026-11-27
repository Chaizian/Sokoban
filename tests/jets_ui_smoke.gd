extends SceneTree
const App = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
var app: Control

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	load("res://tests/ui_harness.gd").isolate_window(self)
	create_timer(30).timeout.connect(func() -> void: quit(2))
	app = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/jets_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"):
		root.size = Vector2i(960, 540)
	app._open_height_demo("jets_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "jets demo loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var session: RefCounted = app._game._session
	await _capture("initial")
	await _press(KEY_DOWN)
	await _press(KEY_LEFT)
	var safe: String = Rules.fingerprint(session.state)
	await _press(KEY_UP)
	check(app._game._modal == "action" and Rules.fingerprint(session.state) == safe, "danger preview does not advance state")
	check(app._game._board._entities["actors:actor_1"].position == Vector3(2.5, 0.5, 2.5), "preview displays future actor position without mutating session")
	await _capture("preview")
	await _press(KEY_ESCAPE)
	check(app._game._modal == "" and Rules.fingerprint(session.state) == safe, "cancel restores live hazard display without advancing history")
	check(app._game._board._entities["actors:actor_1"].position == Vector3(2.5, 0.5, 3.5), "cancel restores live actor position")
	await _press(KEY_UP)
	await _press(KEY_E)
	check(session.state.failed and not session.state.completed and app._game._modal == "failed", "moving shield out of line refreshes jet and fails immediately")
	var failure: String = Rules.fingerprint(session.state)
	await _press(KEY_RIGHT)
	check(Rules.fingerprint(session.state) == failure, "failure isolates board input")
	await _press(KEY_Z)
	check(not session.state.failed and Rules.fingerprint(session.state) == safe, "undo restores shield and safety exactly")
	await _press(KEY_UP)
	await _press(KEY_E)
	check(session.state.failed and app._game._modal == "failed", "confirm preview executes exactly one fatal action")
	await _press(KEY_Z)
	await _press(KEY_R)
	await _press(KEY_ENTER)
	for code: Key in [KEY_LEFT, KEY_DOWN, KEY_DOWN, KEY_RIGHT]:
		await _press(code)
	check(session.state.completed and not session.state.failed, "preserve shield and deliver cargo witness completes")
	await _capture("completed")
	await _press(KEY_ENTER)
	check(app._page_name == "menu" and app._store.profile.completed.is_empty() and not app._store.has_resume(), "jets demo does not modify campaign")
	print("JETS_UI: %d checks, %d failures" % [checks, failures])
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	Input.parse_input_event(event)
	await process_frame

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"):
		return
	await RenderingServer.frame_post_draw
	var suffix: String = "-min" if OS.get_cmdline_user_args().has("--minimum") else ""
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/v2b3-" + label + suffix + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("JETS UI FAIL: " + message)
