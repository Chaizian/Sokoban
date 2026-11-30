extends SceneTree
## 实际GUI的Godot FileDialog确认/取消；不调用file_selected.emit。
const Editor = preload("res://scripts/editor/editor_page.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
var editor: Control
var checks: int = 0
var failures: int = 0
var directory: String

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print("FILE_DIALOG ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func settle() -> void:
	for frame: int in range(8): await process_frame

func key(window: Window, code: Key, ctrl: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.window_id = window.get_window_id()
		event.keycode = code
		event.physical_keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
	await settle()

func click(control: Control) -> void:
	var point: Vector2 = root.get_final_transform() * control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.window_id = root.get_window_id()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
	await settle()

func button(label: String) -> Button:
	for node: Node in editor.find_children("*", "Button", true, false):
		if node.text == label and node.is_visible_in_tree(): return node
	return null

func snapshot() -> String:
	var draft: String = editor.repository.directory.path_join("draft.json")
	return Codec.canonical({
		"definition": editor.document.export_definition(),
		"undo": editor.document._undo_stack,
		"redo": editor.document._redo_stack,
		"saved": editor.document._saved,
		"dirty": editor.document.is_dirty(),
		"draft": FileAccess.get_file_as_string(draft) if FileAccess.file_exists(draft) else "<absent>",
		"backup": FileAccess.get_file_as_string(draft + ".bak") if FileAccess.file_exists(draft + ".bak") else "<absent>"
	})

func shield(dialog: FileDialog) -> void:
	# 两栈均非空、草稿仍脏，避免空历史造成假阳性。
	check(not editor.document._undo_stack.is_empty() and not editor.document._redo_stack.is_empty() and editor.document.is_dirty(), "shield has meaningful dirty undo/redo fixture")
	var before: String = snapshot()
	for code: Key in [KEY_Z, KEY_Y, KEY_S]:
		await key(dialog, code, true)
		check(snapshot() == before, "%s Ctrl%s preserves document/history/saved draft" % [dialog.name, OS.get_keycode_string(code)])

func open_dialog(label: String, dialog: FileDialog) -> void:
	var target: Button = button(label)
	check(target != null, label + " advanced button exists")
	if target != null:
		editor._property_content.get_parent().ensure_control_visible(target)
		await settle()
		await click(target)
	check(dialog.visible, label + " mouse opens FileDialog")
	if not dialog.visible:
		# 入口缺陷不隐藏；后续仍覆盖弹窗自身，最终保持失败退出。
		print("FILE_DIALOG BOUNDARY popup fallback after failed mouse entry")
		dialog.popup_centered(Vector2i(800, 500))
		await settle()
	check(not dialog.use_native_dialog and root.gui_embed_subwindows, "Godot embedded FileDialog (not Windows shell)")
	dialog.current_dir = directory
	await settle()

func run() -> void:
	create_timer(75).timeout.connect(func() -> void: printerr("FILE_DIALOG TIMEOUT"); quit(2))
	Harness.isolate_window(self)
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720) if OS.get_cmdline_user_args().has("--wide") else Vector2i(960, 540)
	directory = ProjectSettings.globalize_path("user://file_dialog_%d" % OS.get_process_id())
	check(DirAccess.make_dir_recursive_absolute(directory) == OK, "isolated temp directory")
	editor = Editor.new()
	editor.save_directory = directory.path_join("repository")
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await settle()
	editor._import_path("res://data/demos/automatic_mechanisms_demo.json")
	check(editor.document.validate().ok, "existing demo fixture valid")
	editor._save_draft()
	# 标题编辑只准备有意义的两栈；不修改RuntimeState。
	editor.document.set_title("文件弹窗测试A")
	editor.document.set_title("文件弹窗测试B")
	editor.document.undo()
	editor._refresh()
	check(not editor.document._undo_stack.is_empty() and not editor.document._redo_stack.is_empty() and editor.document.is_dirty(), "nonempty undo/redo and dirty fixture")
	var expected: String = Codec.canonical(editor.document.export_definition())
	await click(button("文件 / 高级"))
	await open_dialog("导出JSON", editor._export_dialog)
	var output: String = directory.path_join("keyboard_roundtrip.json")
	var export_dialog: FileDialog = editor._export_dialog
	export_dialog.get_line_edit().text = "keyboard_roundtrip.json"
	export_dialog.get_line_edit().grab_focus()
	await settle()
	check(export_dialog.gui_get_focus_owner() == export_dialog.get_line_edit(), "export filename focus")
	await shield(export_dialog)
	# 文本框自身CtrlZ可以改文件名，确认前重新准备名称。
	export_dialog.get_line_edit().text = "keyboard_roundtrip.json"
	await key(export_dialog, KEY_ENTER)
	check(not export_dialog.visible and FileAccess.file_exists(output), "Enter saves JSON and closes export")
	var loaded: Dictionary = Loader.load_file(output)
	check(loaded.ok, "exported JSON passes public loader")
	# 导入入口对脏草稿会先确认；标记已保存仅为准备入口，不伪造弹窗结果。
	editor._save_draft()
	await open_dialog("导入JSON", editor._import_dialog)
	var import_dialog: FileDialog = editor._import_dialog
	editor.document.set_title("导入前临时标题A")
	editor.document.set_title("导入前临时标题B")
	editor.document.undo()
	import_dialog.current_file = "keyboard_roundtrip.json"
	import_dialog.get_line_edit().grab_focus()
	await settle()
	check(import_dialog.gui_get_focus_owner() == import_dialog.get_line_edit(), "import filename focus")
	await shield(import_dialog)
	import_dialog.get_line_edit().text = "keyboard_roundtrip.json"
	await key(import_dialog, KEY_ENTER)
	check(not import_dialog.visible and editor.document._undo_stack.is_empty() and editor.document._redo_stack.is_empty(), "Enter confirms JSON import and resets edit history")
	check(Codec.canonical(editor.document.export_definition()) == expected, "import semantic roundtrip")
	# 取消测试再次准备两栈和脏状态，导出不要求丢弃确认。
	editor.document.set_title("取消A")
	editor.document.set_title("取消B")
	editor.document.undo()
	editor._refresh()
	await open_dialog("导出JSON", export_dialog)
	var before_cancel: String = snapshot()
	await key(export_dialog, KEY_ESCAPE)
	check(not export_dialog.visible and snapshot() == before_cancel, "Esc cancels export without mutation")
	editor._save_draft()
	await open_dialog("导入JSON", import_dialog)
	before_cancel = snapshot()
	await key(import_dialog, KEY_ESCAPE)
	check(not import_dialog.visible and snapshot() == before_cancel, "Esc cancels import without mutation")
	# 文件选择成功不等于关卡合法：高版本导入失败必须保留全部草稿与历史。
	var future: Dictionary = editor.document.export_definition()
	future.schema_version = 999
	var future_path: String = directory.path_join("future_version.json")
	var file := FileAccess.open(future_path,FileAccess.WRITE)
	check(file != null,"prepare unsupported version file")
	if file != null:
		file.store_string(JSON.stringify(future))
		file.close()
	var before_invalid: String = snapshot()
	await open_dialog("导入JSON",import_dialog)
	import_dialog.get_line_edit().text = "future_version.json"
	import_dialog.get_line_edit().grab_focus()
	await settle()
	await key(import_dialog,KEY_ENTER)
	var invalid: Dictionary = Loader.load_file(future_path)
	check(not import_dialog.visible and not invalid.ok,"Enter selects unsupported file but loader rejects")
	check(snapshot()==before_invalid,"failed import preserves definition, history and saved draft")
	check(editor._status.text=="\n".join(PackedStringArray(invalid.errors)),"failed import explains actual validation error")
	print("FILE_DIALOG checks=%d failures=%d size=%s user=%s" % [checks, failures, root.size, OS.get_user_data_dir()])
	editor.queue_free()
	await process_frame
	quit(1 if failures else 0)

