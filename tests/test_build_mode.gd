extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Canvas = preload("res://scripts/editor/build_canvas.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BUILD FAIL: " + message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	doc.begin_stroke()
	for x: int in range(2, 7):
		check(doc.place(Vector3i(x, 3, 0), "wall").ok, "place wall")
		check(not doc.place(Vector3i(x, 3, 0), "wall").changed, "idempotent wall")
	check(not doc.place(Vector3i(-1, 3, 0), "wall").ok, "failed sample")
	doc.end_stroke()
	var after: Dictionary = doc.export_definition()
	check(doc.undo() and doc.export_definition() == before and not doc.undo(), "one stroke one undo")
	check(doc.redo() and doc.export_definition() == after, "whole stroke redo")
	doc.begin_stroke()
	doc.place(Vector3i(2, 3, 0), "wall")
	doc.place(Vector3i(-1, 3, 0), "wall")
	doc.end_stroke()
	check(doc.undo() and doc.export_definition() == before, "empty/failed stroke no history")
	doc.new_level(9, 7, false, false, false)
	for tool: String in ["actor", "box", "goal", "rock", "jet"]:
		check(doc.place(Vector3i(4, 3, 0), tool).ok, "place " + tool)
		check(not doc.place(Vector3i(4, 3, 0), tool).changed, "idempotent " + tool)
	check(doc.place(Vector3i(4, 3, 0), "jet", "U").changed, "jet direction can change")
	check(doc.definition.hazards.size() == 1 and doc.definition.hazards[0].direction == "U", "jet preserved")
	doc.place(Vector3i(2, 3, 0), "actor")
	doc.place(Vector3i(3, 3, 0), "actor")
	check(doc.definition.actors.size() == 1 and doc.definition.actors[0].position == [3, 3, 0], "unique actor moved")
	doc.place(Vector3i(2, 2, 0), "goal")
	doc.place(Vector3i(2, 2, 0), "box")
	check(doc.definition.goals.any(func(e: Dictionary) -> bool: return e.position == [2, 2, 0]), "goal box coexist")
	var snapshot: Dictionary = doc.export_definition()
	doc.begin_stroke()
	doc.place(Vector3i(2, 2, 0), "air")
	check(not doc.place(Vector3i(2, 2, 0), "air").changed, "erase idempotent")
	check(doc.undo() and doc.export_definition() == snapshot, "undo force ends active stroke")
	doc.begin_stroke()
	doc.place(Vector3i(-1, 2, 0), "wall")
	doc.end_stroke()
	check(doc.redo(), "failed stroke preserves redo")
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.display(doc.export_definition(), 0, 32)
	canvas.stroke_started.connect(doc.begin_stroke)
	canvas.stroke_ended.connect(doc.end_stroke)
	canvas.painted.connect(func(cell: Vector3i, erase: bool) -> void: doc.place(cell, "air" if erase else "wall"))
	before = doc.export_definition()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(70, 134)
	canvas._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(198, 134)
	canvas._gui_input(motion)
	motion.position = Vector2(-10, 134)
	canvas._gui_input(motion)
	check(not canvas._dragging, "bounds force end")
	for x: int in range(2, 7):
		check(doc.definition.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [x, 4, 0] and v.kind == "wall"), "gap filled")
	check(doc.undo() and doc.export_definition() == before, "forced end preserves final sample and undo")
	check(doc.redo(), "drag redo")
	check(Canvas.line_cells(Vector2i(0, 0), Vector2i(5, 3)).size() == 6, "diagonal continuous")
	canvas.free()
	var page := Page.new()
	page.save_directory = "user://build_mode_test_%d" % Time.get_ticks_usec()
	root.add_child(page)
	await process_frame
	await process_frame
	check(page._grid is Canvas and page._palette_buttons.size() == 33, "graphical canvas palette integrated")
	page._palette_buttons[2].pressed.emit()
	check(page._tool.selected == 2 and page._palette_buttons[2].button_pressed, "palette selection synchronized")
	page._paint(Vector3i(2, 3, 0))
	page._paint(Vector3i(2, 3, 0))
	check(page._symbol(page.document.definition, Vector3i(2, 3, 0)) == "·", "legacy toggle preserved")
	if OS.get_cmdline_user_args().has("--capture"):
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/库洛笔试/.dev-logs/build-editor.png")
	page.free()
	print("BUILD MODE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
