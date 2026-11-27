extends SceneTree
const App = preload("res://scenes/main.tscn")
const Height = preload("res://tests/test_height_rules.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
var app: Control

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if OS.get_cmdline_user_args().has("--minimum"):
		root.size = Vector2i(960, 540)
	app = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/height_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	check(app._page_name == "menu", "menu loads")
	app._open_height_demo()
	await process_frame
	await process_frame
	check(app._page_name == "height_demo" and app._game._loaded, "menu opens valid height demo")
	check(app.size.x >= 960 and app._game._board.size.y > 200, "actual root scene exposes full-size playable viewport")
	await _press(KEY_RIGHT, true)
	check(app._game._session.state.actors.actor_1 == Vector3i(1, 3, 1), "Space + direction climbs through actual input")
	await _press(KEY_Z)
	check(app._game._session.state.action_count == 0, "climb keyboard undo")
	# 高度动作也必须沿屏幕方向映射，转动镜头不能改变规则或存档。
	for quadrant: int in range(4):
		for screen: String in ["U", "D", "L", "R"]:
			if app._game._board.screen_direction(screen) == "R":
				var screen_keys: Dictionary = {"U": KEY_UP, "D": KEY_DOWN, "L": KEY_LEFT, "R": KEY_RIGHT}
				await _press(screen_keys[screen], true)
				break
		check(app._game._session.state.actors.actor_1 == Vector3i(1, 3, 1), "rotated camera climb maps to logical east %d" % quadrant)
		await _press(KEY_X)
		check(app._game._session.state.action_count == 0, "climb is a rewindable key action %d" % quadrant)
		app._game._board.rotate_camera(1)
	await _capture("initial")
	for command: Dictionary in Height.witness():
		var keys: Dictionary = {"U": KEY_UP, "D": KEY_DOWN, "L": KEY_LEFT, "R": KEY_RIGHT}
		await _press(keys[command.direction], command.type == "climb")
	check(app._game._modal == "completed", "full keyboard witness reaches completion")
	await _capture("completed")
	await _press(KEY_ENTER)
	check(app._page_name == "menu" and not app._store.has_resume() and app._store.profile.completed.is_empty(), "demo returns to menu without writing campaign progress")
	app._open_height_demo()
	await process_frame
	var pit: Dictionary = Height.fixture()
	pit.maps[0].voxels = pit.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [3, 2, -1])
	app._game._session.configure(pit)
	for command: Dictionary in Height.witness().slice(0, 3):
		app._game._session.perform(command)
	app._game._refresh()
	check(app._game._modal == "failed", "fall failure overlay appears")
	await _capture("failed")
	var failed_hash: String = Rules.fingerprint(app._game._session.state)
	await _press(KEY_LEFT)
	check(failed_hash == Rules.fingerprint(app._game._session.state), "failure modal isolates board input")
	await _press(KEY_Z)
	check(app._game._modal == "" and not app._game._session.state.failed, "failure keyboard undo returns to safe state")
	await _press(KEY_R)
	await _press(KEY_ENTER)
	check(app._game._session.state.action_count == 0, "height restart clears history")
	print("HEIGHT_UI: %d checks, %d failures" % [checks, failures])
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _press(code: Key, climb: bool = false) -> void:
	if climb:
		var names: Dictionary = {KEY_UP: "U", KEY_DOWN: "D", KEY_LEFT: "L", KEY_RIGHT: "R"}
		var page: Control = app._game
		var action: Dictionary = {"type": "climb", "direction": page._board.screen_direction(names[code])}
		await load("res://tests/ui_harness.gd").command(self, page, action)
		return

	if climb:
		_key(KEY_SPACE, true)
	_key(code, true)
	await process_frame
	_key(code, false)
	if climb:
		_key(KEY_SPACE, false)
	await process_frame

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"):
		return
	await RenderingServer.frame_post_draw
	var suffix: String = "-min" if OS.get_cmdline_user_args().has("--minimum") else ""
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/v2a-" + label + suffix + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("HEIGHT UI FAIL: " + message)
