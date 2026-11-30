extends SceneTree
const Editor = preload("res://scripts/editor/editor_page.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var editor: Control
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("CANVAS_NAV FAIL: ",label)
func settle() -> void:
	for frame: int in range(5): await process_frame
func pointer(local: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position=editor._grid.global_position+local
	event.global_position=event.position
	event.button_index=button
	event.pressed=pressed
	Input.parse_input_event(event)
	await process_frame
func run() -> void:
	create_timer(50).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(960,540)
	editor=Editor.new()
	editor.save_directory="user://canvas_nav_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await settle()
	editor.document.new_level(24,24)
	editor._refresh()
	await settle()
	var scroll: ScrollContainer=editor._grid.get_parent()
	scroll.scroll_vertical=120
	await settle()
	var position: Vector2=Vector2(140,200)
	var before_screen: Vector2=editor._grid.global_position+position
	var hash: String=Codec.canonical(editor.document.export_definition())
	await pointer(position,MOUSE_BUTTON_WHEEL_UP,true)
	await settle()
	check(editor._zoom.value==36,"wheel zooms canvas")
	var after_screen: Vector2=editor._grid.global_position+position*(editor._zoom.value/32.0)
	print("CANVAS_ANCHOR before=",before_screen," after=",after_screen," scroll=",scroll.scroll_horizontal,",",scroll.scroll_vertical," range=",scroll.size," grid=",editor._grid.size)
	check(absf(before_screen.y-after_screen.y)<3.0,"pointer anchor preserved on scrollable axis")
	var old_scroll: int=scroll.scroll_vertical
	var local: Vector2=Vector2(140,240)
	await pointer(local,MOUSE_BUTTON_MIDDLE,true)
	var motion:=InputEventMouseMotion.new()
	motion.position=editor._grid.global_position+local+Vector2(0,-60)
	motion.global_position=motion.position
	motion.relative=Vector2(0,-60)
	motion.button_mask=MOUSE_BUTTON_MASK_MIDDLE
	Input.parse_input_event(motion)
	await process_frame
	await pointer(local,MOUSE_BUTTON_MIDDLE,false)
	print("CANVAS_PAN old=",old_scroll," now=",scroll.scroll_vertical," local=",local," gridpos=",editor._grid.global_position)
	check(scroll.scroll_vertical==old_scroll+60,"middle drag pans without painting")
	check(Codec.canonical(editor.document.export_definition())==hash,"navigation never edits draft")
	editor._palette_buttons[6].pressed.emit()
	await pointer(Vector2(180,scroll.scroll_vertical+90),MOUSE_BUTTON_LEFT,true)
	await pointer(Vector2(180,scroll.scroll_vertical+90),MOUSE_BUTTON_LEFT,false)
	print("CANVAS_PAINT goals=",editor.document.export_definition().goals.size()," status=",editor._status.text," tool=",editor._tool.selected)
	check(editor.document.export_definition().goals.size()==2,"paint still works after navigation")
	editor.document.undo()
	check(Codec.canonical(editor.document.export_definition())==hash,"navigation adds no undo entry")
	editor._zoom.value=32
	await settle()
	scroll.scroll_vertical=120
	await settle()
	var burst_anchor:=Vector2(140,200)
	var burst_screen: Vector2=editor._grid.global_position+burst_anchor
	for tick: int in range(2):
		var event:=InputEventMouseButton.new()
		event.position=editor._grid.global_position+burst_anchor
		event.global_position=event.position
		event.button_index=MOUSE_BUTTON_WHEEL_UP
		event.pressed=true
		Input.parse_input_event(event)
	await settle()
	var burst_after: Vector2=editor._grid.global_position+burst_anchor*(editor._zoom.value/32.0)
	check(editor._zoom.value==40 and absf(burst_after.y-burst_screen.y)<3,"same-frame wheel burst keeps anchor")
	editor._tools_panel.show()
	editor._properties_panel.show()
	await settle()
	scroll.scroll_horizontal=120
	scroll.scroll_vertical=120
	await settle()
	var pan_anchor:=Vector2(scroll.scroll_horizontal+100,scroll.scroll_vertical+100)
	await pointer(pan_anchor,MOUSE_BUTTON_MIDDLE,true)
	await pointer(pan_anchor,MOUSE_BUTTON_LEFT,true)
	await pointer(pan_anchor,MOUSE_BUTTON_LEFT,false)
	check(Codec.canonical(editor.document.export_definition())==hash,"left click during middle pan never paints")
	if Codec.canonical(editor.document.export_definition())!=hash:
		editor.document.undo()
		editor._refresh()
	var diagonal:=InputEventMouseMotion.new()
	diagonal.position=editor._grid.global_position+pan_anchor+Vector2(-60,-40)
	diagonal.global_position=diagonal.position
	diagonal.relative=Vector2(-60,-40)
	diagonal.button_mask=MOUSE_BUTTON_MASK_MIDDLE
	Input.parse_input_event(diagonal)
	await process_frame
	var outside_release:=InputEventMouseButton.new()
	outside_release.position=Vector2(5,5)
	outside_release.global_position=outside_release.position
	outside_release.button_index=MOUSE_BUTTON_MIDDLE
	Input.parse_input_event(outside_release)
	await process_frame
	check(scroll.scroll_horizontal==180 and scroll.scroll_vertical==160,"middle pan moves both scroll axes")
	check(not editor._grid._panning,"middle release outside canvas ends navigation")
	await pointer(Vector2(scroll.scroll_horizontal+100,scroll.scroll_vertical+100),MOUSE_BUTTON_MIDDLE,true)
	editor._grid.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(not editor._grid._panning,"focus loss ends pan")
	await pointer(Vector2(scroll.scroll_horizontal+100,scroll.scroll_vertical+100),MOUSE_BUTTON_MIDDLE,true)
	editor._play_draft()
	await settle()
	check(editor._game!=null and not editor._grid._panning,"playtest hides and cancels edit navigation")
	editor._return_from_play()
	await settle()
	check(Codec.canonical(editor.document.export_definition())==hash,"pan edges and play return preserve draft")
	editor._zoom.value=32
	await settle()
	scroll.scroll_horizontal=0
	scroll.scroll_vertical=120
	await settle()
	var rapid_local:=Vector2(140,200)
	var rapid_point: Vector2=editor._grid.global_position+rapid_local
	var expected_cell: Array=[floori(rapid_local.x/32),floori(rapid_local.y/32),0]
	for gesture: Array in [[MOUSE_BUTTON_WHEEL_UP,true],[MOUSE_BUTTON_LEFT,true],[MOUSE_BUTTON_LEFT,false]]:
		var event:=InputEventMouseButton.new()
		event.position=rapid_point
		event.global_position=event.position
		event.button_index=gesture[0]
		event.pressed=gesture[1]
		Input.parse_input_event(event)
	await settle()
	check(editor.document.definition.goals.any(func(goal: Dictionary) -> bool: return goal.position==expected_cell),"same-frame zoom then click paints pointed cell")
	check(editor.document.definition.goals.size()==2,"rapid click does not paint a stale-pointer trail")
	editor.document.undo()
	check(Codec.canonical(editor.document.export_definition())==hash,"rapid zoom stroke undo restores exact draft")
	editor._refresh()
	await settle()
	var before_import:=Vector2i(scroll.scroll_horizontal,scroll.scroll_vertical)
	editor._set_canvas_zoom(40,Vector2(140,200))
	editor._load_level(editor.document.export_definition())
	await settle()
	check(Vector2i(scroll.scroll_horizontal,scroll.scroll_vertical)==before_import and editor._grid.input_offset==Vector2.ZERO,"same-ID import cancels previous navigation callback")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/editor-canvas-navigation-960.png"))
	editor.queue_free()
	await process_frame
	print("CANVAS_NAV checks=",checks," failures=",failures)
	quit(1 if failures else 0)
