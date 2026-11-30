extends SceneTree
const Editor = preload("res://scripts/editor/editor_page.gd")
var editor: Control
const Codec = preload("res://scripts/core/state_codec.gd")
var failures: int = 0
var checks: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("OVERVIEW FAIL: ", label)
func settle() -> void:
	for i: int in range(8): await process_frame
func click(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)
		await process_frame
func button(label: String) -> Button:
	for node: Node in editor.find_children("*", "Button", true, false):
		if node.text == label: return node
	return null
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(40).timeout.connect(func() -> void: quit(2))
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(960,540)
	editor = Editor.new()
	editor.save_directory = "user://overview"
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.document.new_level(24,24)
	editor._refresh()
	await settle()
	var hash: String = Codec.canonical(editor.document.export_definition())
	for dimensions: Vector2i in [Vector2i(960,540),Vector2i(1280,720)]:
		root.size = dimensions
		await settle()
		await click(button("总览").get_global_rect().get_center())
		await settle()
		var scroll: ScrollContainer = editor._grid.get_parent()
		var extent: Vector2 = Vector2.ONE * editor._zoom.value * 24
		check(extent.x <= scroll.size.x and extent.y <= scroll.size.y, "all 24x24 edges visible %s" % dimensions)
		check(button("100%").get_global_rect().end.x < root.size.x, "view controls fit window")
		check(Codec.canonical(editor.document.export_definition()) == hash, "fit leaves draft unchanged")
		editor._basic_buttons[6].pressed.emit()
		await click(editor._grid.global_position + Vector2(21.5,22.5) * editor._zoom.value)
		check(editor.document.export_definition().goals.any(func(g: Dictionary) -> bool: return g.position == [21,22,0]), "edge paint addresses exact cell")
		check(editor.document.undo(), "edge paint undo available")
		editor._refresh()
		check(Codec.canonical(editor.document.export_definition()) == hash, "undo restores exact draft")
		editor._basic_buttons[6].pressed.emit()
		await click(editor._grid.global_position + Vector2(3.5,2.5) * editor._zoom.value)
		check(editor.document.export_definition().goals.any(func(g: Dictionary) -> bool: return g.position == [3,2,0]), "goal shares box cell")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/库洛笔试/.dev-logs/editor-overview-%d.png" % dimensions.x)
		editor.document.undo()
		editor._refresh()
		await click(button("100%").get_global_rect().get_center())
		await settle()
		check(editor._zoom.value == 32, "100 percent returns to 32 pixels")
		check(editor.document.redo(), "view preserves redo entry")
		editor.document.undo()
		editor._refresh()
		editor._title.text = "未应用名称"
		await click(button("总览").get_global_rect().get_center())
		await settle()
		# 按钮获得焦点会提交名称，这是既有文本行为；直接视图缩放不应重写输入。
		editor._title.text = "待输入"
		editor._zoom_canvas(1, Vector2(50,50))
		check(editor._title.text == "待输入", "zoom preserves pending text")
		editor._title.text = editor.document.definition.title
		if editor.document.definition.title != "新关卡":
			editor.document.undo()
			editor._refresh()
		check(Codec.canonical(editor.document.export_definition()) == hash, "view roundtrip preserves draft")
		check(not editor.document.undo(), "view adds no undo history")
	print("OVERVIEW checks=",checks," failures=",failures)
	editor.queue_free()
	await process_frame
	quit(1 if failures else 0)

