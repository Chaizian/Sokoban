extends SceneTree
const App = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
var failures: int = 0
var checks: int = 0
var app: Control

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(30).timeout.connect(func() -> void: quit(2))
	app = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/rocks_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"):
		root.size = Vector2i(960, 540)
	app._open_height_demo("rocks_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "collapse demo loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var session: RefCounted = app._game._session
	var initial: String = Rules.fingerprint(session.state)
	var rock_node: Node3D = app._game._board._entities["rocks:rock_1"]
	await _capture("initial")
	await _press(KEY_RIGHT, false)
	check(Rules.fingerprint(session.state) == initial, "ordinary contact cannot break support")
	await _press(KEY_RIGHT, true)
	check(app._game._modal == "bomb" and Rules.fingerprint(session.state) == initial, "bomb preview is read only")
	await _press(KEY_DOWN, false)
	check(Rules.fingerprint(session.state) == initial, "preview locks board input")
	await _capture("preview")
	await _press(KEY_ESCAPE, false)
	check(Rules.fingerprint(session.state) == initial and session.history.is_empty(), "cancel preview preserves inventory and history")
	await _press(KEY_RIGHT, true)
	await _press(KEY_ENTER, false)
	check(session.state.rocks.rock_1 == Vector3i(2, 2, 0), "bomb removes support and settles box")
	check(app._game._board._entities["rocks:rock_1"] == rock_node and rock_node.position == Vector3(2.5, 0.5, 2.5), "view reuses rock node and follows authoritative height")
	var fallen: String = Rules.fingerprint(session.state)
	await _press(KEY_RIGHT, false)
	check(Rules.fingerprint(session.state) == fallen, "fallen rock cannot be pushed")
	check(session.state.action_count == 1 and session.state.move_count == 0 and session.state.item_use_count == 1, "bomb counts one action, no movement")
	check(session.state.inventory.actor_1.wall_bomb == 0, "bomb inventory decrements")
	await _capture("fallen")
	# 使用独立存储服务，证明命令重放恢复，而非只复制内存。
	var store := Store.new(app.save_directory.path_join("replay"))
	check(store.load_all().ok, "isolated store loads")
	store.entries[0].id = session.definition.id
	store.entries[0].definition = session.definition
	check(store.save_session(0, session).ok, "bomb witness can persist")
	var reloaded := Store.new(app.save_directory.path_join("replay"))
	check(reloaded.load_all().ok, "reopen bomb save documents")
	reloaded.entries[0].id = session.definition.id
	reloaded.entries[0].definition = session.definition
	var restored: Dictionary = reloaded.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "bomb replay restores exact state")
	if restored.ok:
		check(restored.session.undo() and Rules.fingerprint(restored.session.state) == initial, "restored undo recovers support box and inventory")
	await _press(KEY_Z, false)
	check(Rules.fingerprint(session.state) == initial, "keyboard undo recovers full bomb transaction")
	await _press(KEY_RIGHT, true)
	await _press(KEY_ENTER, false)
	await _press(KEY_RIGHT, false, true)
	await _press(KEY_RIGHT, false)
	check(session.state.completed and app._game._modal == "completed", "bomb then transport reaches completion")
	await _press(KEY_ENTER, false)
	check(app._page_name == "menu" and app._store.profile.completed.is_empty() and not app._store.has_resume(), "demo does not overwrite campaign")
	print("ROCKS_UI: %d checks, %d failures" % [checks, failures])
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _press(code: Key, bomb: bool, climb: bool = false) -> void:
	if bomb or climb:
		var names: Dictionary = {KEY_UP: "U", KEY_DOWN: "D", KEY_LEFT: "L", KEY_RIGHT: "R"}
		var page: Control = app._game
		var action: Dictionary = {"type": "climb", "direction": page._board.screen_direction(names[code])}
		if bomb: await load("res://tests/ui_harness.gd").interact(self, page, action.direction)
		else: await load("res://tests/ui_harness.gd").command(self, page, action)
		return

	if climb:
		var held := InputEventKey.new()
		held.physical_keycode = KEY_SPACE
		held.pressed = true
		Input.parse_input_event(held)
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.shift_pressed = bomb
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = false
	Input.parse_input_event(event)
	if climb:
		var held := InputEventKey.new()
		held.physical_keycode = KEY_SPACE
		held.pressed = false
		Input.parse_input_event(held)
	await process_frame

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"):
		return
	await RenderingServer.frame_post_draw
	var suffix: String = "-min" if OS.get_cmdline_user_args().has("--minimum") else ""
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/v2b2-" + label + suffix + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ROCKS UI FAIL: " + message)
