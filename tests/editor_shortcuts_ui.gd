extends SceneTree
const Editor = preload("res://scripts/editor/editor_page.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var checks: int=0
var failures: int=0
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("EDITOR_KEYS FAIL: ",label)
func chord(code: Key, shift: bool=false) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.ctrl_pressed=true
		event.shift_pressed=shift
		event.pressed=pressed
		Input.parse_input_event(event)
		await process_frame
func run() -> void:
	create_timer(45).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(960,540)
	var editor: Control=Editor.new()
	editor.save_directory="user://editor_keys_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var initial: String=Codec.canonical(editor.document.export_definition())
	editor.document.place(Vector3i(4,4,0),"wall")
	editor._refresh()
	var edited: String=Codec.canonical(editor.document.export_definition())
	await chord(KEY_Z)
	check(Codec.canonical(editor.document.export_definition())==initial,"CtrlZ undoes map edit")
	await chord(KEY_Y)
	check(Codec.canonical(editor.document.export_definition())==edited,"CtrlY redoes map edit")
	await chord(KEY_Z)
	await chord(KEY_Z,true)
	check(Codec.canonical(editor.document.export_definition())==edited,"CtrlShiftZ redoes")
	await chord(KEY_S)
	check(editor.repository.load_draft().ok and not editor.document.is_dirty(),"CtrlS saves draft")
	editor._title.grab_focus()
	editor._title.caret_column=editor._title.text.length()
	editor._title.insert_text_at_caret("abc")
	var typed: String=editor._title.text
	await chord(KEY_Z)
	check(editor._title.text!=typed and Codec.canonical(editor.document.export_definition())==edited,"text field owns its own undo")
	editor._title.text="快捷键关卡"
	await chord(KEY_S)
	check(editor.document.definition.title=="快捷键关卡" and editor.repository.load_draft().definition.title=="快捷键关卡","save applies pending name")
	editor._play_draft()
	await process_frame
	var before_play: String=Codec.canonical(editor.document.export_definition())
	await chord(KEY_Z)
	check(editor._game!=null and Codec.canonical(editor.document.export_definition())==before_play,"hidden editor does not consume play shortcut")
	editor._return_from_play()
	editor.queue_free()
	await process_frame
	print("EDITOR_KEYS checks=",checks," failures=",failures)
	quit(1 if failures else 0)
