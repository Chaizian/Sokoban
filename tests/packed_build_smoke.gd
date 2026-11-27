extends SceneTree
## 从源码外启动PCK/独立EXE时的QA入口；本脚本不随游戏打包。
const App = preload("res://scenes/main.tscn")
const Game = preload("res://scripts/ui/game_page.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var app: Control
var directory: String
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _spawn() -> void:
	app = App.instantiate()
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	await process_frame

func _run() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	root.unfocusable = true
	node_added.connect(func(node: Node) -> void:
		if node is Game:
			node.ready.connect(func() -> void:
				var callback := Callable(node, "_on_focus_exited")
				if root.focus_exited.is_connected(callback): root.focus_exited.disconnect(callback), CONNECT_ONE_SHOT))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.has("--directory") or not args.has("--chapter-report") or not args.has("--tag-report"):
		printerr("FAIL: packed QA requires isolated directory and external command reports")
		quit(1)
		return
	directory = args[args.find("--directory") + 1]
	var chapter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--chapter-report") + 1]))
	var tags: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--tag-report") + 1]))
	await _spawn()
	if args.has("--minimum"): root.size = Vector2i(960, 540)
	check(app._ready_ok and app._store.entries.size() == 12, "packed catalog and twelve definitions load")
	check(not FileAccess.file_exists("res://docs/product.md") and not FileAccess.file_exists("res://tests/ui_harness.gd") and not FileAccess.file_exists("res://tools/verify_project.ps1"), "developer files excluded from pack")
	check(app._store.save_settings({"free_select": true}).ok, "packed settings writable in isolated storage")
	app._open_level(9)
	await process_frame
	for index: int in range(7): await _command(app._game, chapter.commands[index])
	var expected: String = Rules.fingerprint(app._game._session.state)
	check(not app._game._session.state.cell_overrides.main.is_empty(), "packed elemental state changed")
	app._show_menu()
	app.queue_free()
	await process_frame
	await _spawn()
	app._continue_game()
	await process_frame
	check(app._active_index == 9 and Rules.fingerprint(app._game._session.state) == expected and app._game._session.history.size() == 7, "packed formal resume and full undo survive App recreation")
	app._show_menu()
	app._open_editor()
	await process_frame
	var editor: Control = app._editor
	editor._import_path("res://data/demos/tagged_goals_demo.json")
	check(editor.document.validate().ok, "packed editor imports bundled tagged JSON")
	var draft: String = Codec.canonical(editor.document.export_definition())
	editor._save_draft()
	editor._save_level()
	editor._export_path(directory.path_join("exported.json"))
	check(editor.repository.load_draft().ok and editor.repository.list_levels().entries.size() == 1 and FileAccess.file_exists(directory.path_join("exported.json")), "packed draft playable file and export writable")
	editor._play_draft()
	await process_frame
	for command: Dictionary in tags.commands: await _command(editor._game, command)
	check(editor._game._session.state.completed and editor._game._match_hint.text == "已配对 2 / 2", "packed keyboard matching game completes")
	editor._return_from_play()
	editor._import_path(directory.path_join("exported.json"))
	check(Codec.canonical(editor.document.export_definition()) == draft, "packed play return and JSON roundtrip exact")
	if args.has("--capture"):
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(directory.path_join("packed-editor.png")) == OK, "packed screenshot")
	app._show_menu()
	app._open_height_demo("weighted_boxes_demo")
	await process_frame
	var weight_commands: Array[Dictionary] = [{"type": "move", "direction": "L"}, {"type": "move", "direction": "L"}, {"type": "magnet", "direction": "U"}]
	if app._game != null:
		var start: String = Rules.fingerprint(app._game._session.state)
		await _command(app._game, {"type": "move", "direction": "U"})
		check(Rules.fingerprint(app._game._session.state) == start and app._game._status.text.contains("搬运力量"), "packed heavy push rejects atomically")
		for command: Dictionary in weight_commands: await _command(app._game, command)
		check(app._game._session.state.completed and app._game._session.state.action_count == 3, "packed magnet transports heavy cargo")
	else: check(false, "packed weighted JSON and scripts available")
	app._show_menu()
	app._open_editor()
	await process_frame
	editor = app._editor
	editor._import_path("res://data/demos/weighted_boxes_demo.json")
	editor._palette_buttons[22].pressed.emit()
	editor._tag.select(2)
	editor._grid.painted.emit(Vector3i(3, 2, 0), false)
	editor._palette_buttons[6].pressed.emit()
	editor._grid.painted.emit(Vector3i(2, 2, 0), false)
	check(editor.document.validate().ok and editor.document.export_definition().boxes[0].tag == "triangle" and editor.document.export_definition().boxes[0].weight == 2, "packed authoring combines heavy box with triangle tag")
	editor._play_draft()
	await process_frame
	for command: Dictionary in weight_commands: await _command(editor._game, command)
	check(editor._game._session.state.completed, "packed combined weight and label rules complete")
	app.queue_free()
	await process_frame
	await _spawn()
	app._open_editor()
	await process_frame
	var listed: Dictionary = app._editor.repository.list_levels()
	check(listed.ok and listed.entries.size() == 1 and not app._editor.repository.best_label(listed.entries[0]).is_empty(), "packed custom level and actual score persist")
	check(app._store.has_resume(), "custom play preserves formal resume")
	app.queue_free()
	await process_frame
	print("PACKED_BUILD: %d checks, %d failures; isolated=%s" % [checks, failures, directory])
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

func _direction(page: Control, direction: String) -> Key:
	var keys: Dictionary = {"U": KEY_UP, "D": KEY_DOWN, "L": KEY_LEFT, "R": KEY_RIGHT}
	for screen: String in keys:
		if page._board.screen_direction(screen) == direction: return keys[screen]
	return KEY_NONE

func _command(page: Control, command: Dictionary) -> void:
	if command.type == "move": await _press(_direction(page, command.direction))
	else:
		await _press(KEY_E)
		if page._modal == "choose":
			await _press(_direction(page, command.direction))
			await _press(KEY_E)
	if page._modal in ["bomb", "action"]: await _press(KEY_E)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
