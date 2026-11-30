extends SceneTree
const Editor = preload("res://scripts/editor/editor_page.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var editor: Control
var failures: int = 0
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok: failures += 1
func settle() -> void:
	for frame: int in range(8): await process_frame
func click(control: Control) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = control.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event)
		await process_frame
func paint(cell: Vector2i) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = editor._grid.global_position + (Vector2(cell) + Vector2.ONE * 0.5) * editor._grid.cell_size
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event)
		await process_frame
func _run() -> void:
	create_timer(45).timeout.connect(func() -> void: quit(2))
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280,720)
	editor = Editor.new()
	editor.save_directory = "user://palette_" + str(OS.get_process_id())
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await settle()
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,540)]:
		root.size = dimensions
		await settle()
		for index: int in [1,2,4,5,6,0]:
			var button: Button = editor._basic_buttons[index]
			check(button.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(dimensions)).encloses(button.get_global_rect()), "basic visible %d at %s" % [index, dimensions])
		await click(editor._basic_buttons[6])
		check(editor._tool.selected == 6 and editor._basic_buttons[6].button_pressed, "pointer selects goal at " + str(dimensions))
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../.dev-logs/palette-v2/palette-%d.png" % dimensions.x)
	# Start from default draft, remove existing goal through UI, then draw a replacement.
	var old: Array = editor.document.definition.goals[0].position
	await click(editor._basic_buttons[0])
	await paint(Vector2i(old[0],old[1]))
	await click(editor._basic_buttons[6])
	await paint(Vector2i(4,3))
	check(editor.document.definition.goals.size() == 1 and editor.document.definition.goals[0].position == [4,3,0], "pointer draws goal")
	var goal_state: String = Codec.canonical(editor.document.export_definition())
	await click(editor._basic_buttons[5])
	await paint(Vector2i(4,3))
	check(editor.document.definition.goals.size() == 1 and editor._symbol(editor.document.definition, Vector3i(4,3,0)) == "$", "box and goal share cell")
	check(editor.document.undo(), "undo box stroke")
	editor._refresh()
	check(Codec.canonical(editor.document.export_definition()) == goal_state, "undo restores full goal state")
	editor._save_draft()
	check(not editor.document.is_dirty() and editor.repository.load_draft().ok, "draft saved and readable")
	editor._save_level()
	check(editor._entries.size() == 1, "custom level saved")
	var saved: String = Codec.canonical(editor.document.export_definition())
	var tool: int = editor._tool.selected
	editor._play_draft()
	await settle()
	check(is_instance_valid(editor._game), "play draft starts public game")
	editor._return_from_play()
	await settle()
	check(editor._game == null and editor._scroll.visible and editor._tool.selected == tool and Codec.canonical(editor.document.export_definition()) == saved, "return preserves draft and tool")
	# Legacy format and each tab must leave the fixed palette accessible.
	editor._palette_buttons[9].pressed.emit()
	check(editor._brush_help.text.contains("自动"),"automatic spring help matches rules")
	editor._import_path("res://data/demos/explicit_controls_demo.json")
	editor._palette_buttons[9].pressed.emit()
	check(editor._brush_help.text.contains("操作位") and not editor._brush_help.text.contains("自动"),"imported manual spring help matches declared rules")
	editor._tools_panel.show()
	for tab: int in range(4):
		editor._palette_tabs.current_tab = tab
		await settle()
		check(editor._basic_buttons[6].is_visible_in_tree(), "goal visible with legacy tab %d" % tab)
		check(editor._palette_tabs.get_tab_title(tab).length() > 2, "category has full name %d" % tab)
	print("EDITOR_PALETTE_ACCESS failures=",failures)
	editor.queue_free()
	await process_frame
	quit(1 if failures else 0)
