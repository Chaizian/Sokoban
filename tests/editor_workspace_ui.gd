extends SceneTree
const Editor = preload("res://scripts/editor/editor_page.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var failures: int = 0
var editor: Control
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, label: String) -> void:
	if not ok: failures += 1; printerr("FAIL: ", label)
func settle() -> void:
	for i: int in range(5): await process_frame
func _run() -> void:
	create_timer(45).timeout.connect(func() -> void: quit(2))
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280,720)
	editor = Editor.new()
	editor.save_directory = "user://workspace_" + str(OS.get_process_id())
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await settle()
	for dimensions: Vector2i in [Vector2i(1280,720), Vector2i(960,540)]:
		root.size = dimensions
		await settle()
		var screen := Rect2(Vector2.ZERO, Vector2(dimensions))
		check(screen.encloses(editor._scroll.get_global_rect()), "fixed root bounds " + str(dimensions))
		for button: Node in editor._workspace.get_child(0).get_children():
			check(screen.encloses(button.get_global_rect()), "file button bounds " + button.text)
		check(screen.encloses(editor._coordinate.get_global_rect()) and editor._coordinate.is_visible_in_tree(), "persistent coordinate")
		editor._tools_panel.show()
		editor._properties_panel.show()
		await settle()
		check(screen.encloses(editor._properties_panel.get_global_rect()), "expanded properties bounds")
		check(editor._grid.get_parent().size.x >= 200, "usable canvas with both panels")
		editor._palette_buttons[9].pressed.emit()
		check(editor._tool.selected == 9 and editor._palette_buttons[9].button_pressed, "selected spring")
		check(editor._spring_fields.visible and not editor._portal_fields.visible and not editor._tag_fields.visible, "relevant spring fields")
		editor._palette_buttons[5].pressed.emit()
		check(editor._tag_fields.visible and not editor._spring_fields.visible and not editor._direction_fields.visible, "relevant box fields")
		editor._layer.value = 1
		editor._grid._sample(Vector2(48,48))
		check(editor._coordinate.text.contains("高度=1"), "hover includes layer")
		editor._layer.value = 0
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../.dev-logs/editor-workspace-expanded-%d.png" % dimensions.x)
		editor._tools_panel.hide()
		editor._properties_panel.hide()
		await settle()
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../.dev-logs/editor-workspace-%d.png" % dimensions.x)
	editor._new()
	check(not editor._palette_buttons[21].visible and not editor._palette_buttons[27].visible and editor._palette_buttons[32].visible, "automatic tool filtering")
	var raw_before: String = Codec.canonical(editor.document.export_definition())
	editor._preview_original.button_pressed = true
	editor._preview_original.button_pressed = false
	check(Codec.canonical(editor.document.export_definition()) == raw_before, "preview leaves draft unchanged")
	# Actual GUI pointer stroke and whole-stroke undo.
	editor._palette_buttons[2].pressed.emit()
	var before: String = Codec.canonical(editor.document.export_definition())
	await pointer(Vector2(48,144), true)
	var motion := InputEventMouseMotion.new()
	motion.position = editor._grid.global_position + Vector2(208,144)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion)
	await process_frame
	await pointer(Vector2(208,144), false)
	check(Codec.canonical(editor.document.export_definition()) != before, "real GUI drag paints")
	var after: String = Codec.canonical(editor.document.export_definition())
	await pointer(Vector2(48,144), true, MOUSE_BUTTON_RIGHT)
	await pointer(Vector2(48,144), false, MOUSE_BUTTON_RIGHT)
	check(Codec.canonical(editor.document.export_definition()) != after, "right click erases")
	editor.document.undo()
	check(Codec.canonical(editor.document.export_definition()) == after, "erase undo")
	editor.document.undo()
	check(Codec.canonical(editor.document.export_definition()) == before, "whole drag undo")
	editor.document.place(Vector3i(6,4,0),"wall")
	editor.document.undo()
	var cancelled_before: String = Codec.canonical(editor.document.export_definition())
	await pointer(Vector2(80,112),true)
	await Harness.press(self,KEY_ESCAPE)
	check(Codec.canonical(editor.document.export_definition()) == cancelled_before and not editor._grid._dragging,"Esc cancels current stroke")
	await pointer(Vector2(80,112),false)
	check(editor.document.redo(),"cancel preserves previous redo")
	editor.document.undo()
	editor._import_path("res://data/demos/explicit_controls_demo.json")
	await settle()
	check(not editor._palette_buttons[32].visible and editor._palette_tabs.get_tab_count() == 4, "legacy categories")
	# Canvas exit commits one stroke and prevents painting on re-entry without press.
	editor._tool.select(2)
	var boundary_before: String = Codec.canonical(editor.document.export_definition())
	editor._grid._dragging = true
	editor._grid.stroke_started.emit()
	editor._grid._sample(Vector2(48,144))
	editor._grid.mouse_exited.emit()
	check(not editor._grid._dragging, "canvas exit ends stroke")
	editor.document.undo()
	check(Codec.canonical(editor.document.export_definition()) == boundary_before, "boundary stroke undo")
	editor._save_draft()
	editor._title.text = "尚未离开输入框的新名称"
	editor.request_exit("menu")
	check(editor._confirm.visible and editor._dirty_mark.text=="未保存","pending name blocks unconfirmed exit")
	editor._confirm.hide()
	editor._save_draft()
	check(editor.document.definition.title=="尚未离开输入框的新名称" and editor._dirty_mark.text=="已保存","save applies pending name")
	var saved: String = Codec.canonical(editor.document.export_definition())
	editor._play_draft()
	await settle()
	editor._return_from_play()
	await settle()
	check(Codec.canonical(editor.document.export_definition()) == saved and editor._scroll.visible, "play return preserves imported draft")
	var actor: Array = editor.document.definition.actors[0].position
	editor.document.place(Vector3i(actor[0],actor[1],actor[2]),"air")
	editor._refresh()
	editor._view._inspect_at(Vector2(20,20))
	check(editor.document.definition.actors.is_empty() and not editor.document.validate().ok,"draft without actor stays editable and is not publishable")
	editor._save_draft()
	check(not editor.document.is_dirty(),"incomplete actor draft saves")
	editor._load_level(JSON.parse_string(saved))
	print("EDITOR_WORKSPACE failures=", failures)
	editor.queue_free()
	await process_frame
	quit(1 if failures else 0)
func pointer(local: Vector2, pressed: bool, button: int = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = editor._grid.global_position + local
	event.button_index = button
	event.pressed = pressed
	root.push_input(event)
	await process_frame
