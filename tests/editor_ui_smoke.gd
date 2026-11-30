extends SceneTree
const App = preload("res://scenes/main.tscn")
const Codec = preload("res://scripts/core/state_codec.gd")
var app: Control
var editor: Control
var directory: String
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	load("res://tests/ui_harness.gd").isolate_window(self)
	create_timer(60).timeout.connect(func() -> void: quit(2))
	directory = ProjectSettings.globalize_path("res://../.dev-logs/editor_ui_%d" % Time.get_ticks_usec())
	app = App.instantiate()
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"):
		root.size = Vector2i(960, 540)
	app._open_editor()
	await process_frame
	await process_frame
	editor = app._editor
	check(editor != null and editor.document.validate().ok, "menu opens structurally valid new draft")
	var original: Dictionary = editor.document.export_definition()
	var initial: String = Codec.canonical(original)
	editor._palette_buttons[2].pressed.emit()
	var canvas: Control = editor._grid
	await _pointer(canvas, Vector2(48, 144), true, true)
	await _pointer(canvas, Vector2(208, 144), true, false)
	await _pointer(canvas, Vector2(208, 144), false, true)
	var painted: bool = true
	for x: int in range(1, 7):
		painted = painted and editor.document.definition.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [x, 4, 0] and v.kind == "wall")
	if not painted:
		print("EDITOR_DRAG geometry=",canvas.get_global_rect()," cell=",canvas.cell_size," hover=",canvas._hover," transform=",root.get_final_transform())
		print("EDITOR_DRAG walls=",editor.document.definition.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.kind == "wall" and int(v.position[2]) == 0))
	check(painted, "viewport mouse drag places continuous wall stroke")
	await _click("撤销")
	check(Codec.canonical(editor.document.export_definition()) == initial, "mouse stroke undoes as single edit")
	editor._tool.selected = 2
	editor._paint(Vector3i(6, 4, 0))
	check(Codec.canonical(editor.document.export_definition()) != initial, "grid tool paints draft")
	await _click("撤销")
	check(Codec.canonical(editor.document.export_definition()) == initial, "editor undo is exact")
	await _click("重做")
	check(Codec.canonical(editor.document.export_definition()) != initial, "editor redo restores edit")
	await _click("撤销")
	editor._tool.selected = 0
	editor._paint(Vector3i(7, 5, 0))
	check(not editor.document.validate().ok, "incomplete draft is not a playable export")
	editor._save_draft()
	var incomplete: String = Codec.canonical(editor.document.export_definition())
	editor._new()
	editor._restore_draft()
	check(Codec.canonical(editor.document.export_definition()) == incomplete, "incomplete saved draft round trips")
	editor._load_level(original)
	editor._save_level()
	check(editor._entries.size() == 1, "saved playable level appears in custom list")
	var output: String = directory.path_join("roundtrip.json")
	editor._export_path(output)
	check(FileAccess.file_exists(output), "JSON export writes file")
	editor._import_path(output)
	check(Codec.canonical(editor.document.export_definition()) == initial, "export reimport preserves semantic definition")
	check(editor._symbol(editor.document.export_definition(), Vector3i(3, 2, 0)) == "$", "JSON integer coordinates remain visible and editable")
	var bad_path: String = directory.path_join("bad.json")
	var bad := FileAccess.open(bad_path, FileAccess.WRITE)
	bad.store_string("{broken")
	bad.close()
	editor._import_path(bad_path)
	check(Codec.canonical(editor.document.export_definition()) == initial, "invalid import leaves valid draft intact")
	var changed: Dictionary = original.duplicate(true)
	changed.boxes[0].position = [4, 2, 0]
	editor._load_level(changed)
	editor._save_level()
	check(editor._confirm.visible, "same-ID layout change asks before overwrite")
	editor._confirm.hide()
	check(Codec.canonical(editor.repository.list_levels().entries[0]) == initial, "cancel overwrite preserves saved level")
	editor._load_level(original)
	await _click("检查可解性")
	check(editor._solving, "solver runs asynchronously with cancellation available")
	await _click("取消求解")
	for frame: int in range(20):
		if not editor._solving: break
		await process_frame
	check(not editor._solving and editor._solve_status.text.contains("未知"), "cancelled editor search reports unknown")
	await _capture("edit")
	var tool: int = editor._tool.selected
	var layer: float = editor._layer.value
	var blocked_scores: String = editor.repository.directory.path_join("scores")
	var blocked := FileAccess.open(blocked_scores, FileAccess.WRITE)
	blocked.store_string("test-owned obstruction")
	blocked.close()
	editor._play_draft()
	await process_frame
	for direction: String in "DRRRRRURDDD":
		await _press({"U": KEY_UP, "D": KEY_DOWN, "L": KEY_LEFT, "R": KEY_RIGHT}[direction])
	check(editor._game != null and editor._game._session.state.completed, "custom play uses public rules and can complete")
	check(not editor._score_error.is_empty() and editor._game._retry_button.visible, "custom score failure remains visible with retry")
	editor._return_from_play()
	check(editor._confirm.visible and editor._game != null, "leaving unsaved score requires confirmation")
	editor._confirm.hide()
	check(DirAccess.remove_absolute(blocked_scores) == OK, "remove isolated test-owned score obstruction")
	editor._game.navigation_requested.emit("retry_save")
	check(editor._score_error.is_empty(), "retry saves completion without leaving game")
	check(not editor.repository.best_label(original).is_empty(), "custom completion stores its own content-scoped best score")
	await _capture("completed")
	await _press(KEY_ENTER)
	check(editor._game == null and Codec.canonical(editor.document.export_definition()) == initial, "completion returns to original draft")
	check(editor._tool.selected == tool and editor._layer.value == layer, "play return retains tool and layer")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "custom play does not write campaign progress")
	editor._tool.selected = 2
	editor._paint(Vector3i(6, 4, 0))
	var unsaved: String = Codec.canonical(editor.document.export_definition())
	editor._list.select(0)
	editor._play(editor._selected())
	await process_frame
	editor._return_from_play()
	check(Codec.canonical(editor.document.export_definition()) == unsaved, "list play preserves different unsaved draft")
	editor.request_exit("menu")
	check(editor._confirm.visible and app._page_name == "editor", "dirty departure asks before discarding")
	editor._confirm.hide()
	check(Codec.canonical(editor.document.export_definition()) == unsaved, "cancel departure retains draft")
	editor._list.select(0)
	editor._delete_selected()
	check(editor._confirm.visible and editor._entries.size() == 1, "custom deletion asks before mutation")
	editor._confirm.hide()
	editor._delete_selected()
	editor._confirm.confirmed.emit()
	await process_frame
	check(editor._entries.is_empty() and Codec.canonical(editor.document.export_definition()) == unsaved, "confirmed deletion removes list entry without changing draft")
	editor._width.value = 24
	editor._depth.value = 24
	editor._new()
	check(editor._grid.definition.maps[0].bounds.width == 24 and editor._grid.custom_minimum_size.x == 24 * editor._zoom.value and editor.document.validate().ok, "maximum 24 by24 draft produces complete scrollable canvas")
	editor._layer.value = 4
	editor._tool.selected = 2
	editor._paint(Vector3i(22, 22, 4))
	check(editor._symbol(editor.document.export_definition(), Vector3i(22, 22, 4)) == "#", "maximum layer can be drawn without changing lower cells")
	editor.request_exit("menu")
	editor._confirm.confirmed.emit()
	await process_frame
	check(app._page_name == "menu", "confirmed departure returns to menu")
	print("EDITOR_UI: %d checks, %d failures" % [checks, failures])
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _pointer(canvas: Control, point: Vector2, held: bool, button: bool) -> void:
	var position: Vector2 = root.get_final_transform() * canvas.get_global_transform_with_canvas() * point
	var event: InputEventMouse
	if button:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = held
		event = click
	else:
		event = InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(event)
	await process_frame
	await process_frame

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

func _click(label: String) -> void:
	for node: Node in editor.find_children("*", "Button", true, false):
		if node.text == label:
			node.pressed.emit()
			await process_frame
			return
	check(false, "button missing: " + label)

func _capture(label: String) -> void:
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var suffix: String = "-min" if OS.get_cmdline_user_args().has("--minimum") else ""
		root.get_texture().get_image().save_png(directory.path_join("editor-" + label + suffix + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("EDITOR UI FAIL: " + message)
