extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ICE EDITOR FAIL: " + message)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	doc.begin_stroke()
	check(doc.place(Vector3i(3, 2, 0), "ice").ok, "ice brush")
	check(not doc.place(Vector3i(3, 2, 0), "ice").changed, "idempotent")
	check(doc.place(Vector3i(4, 2, 0), "ice").ok, "ice stroke")
	doc.end_stroke()
	var after: Dictionary = doc.export_definition()
	check(after.boxes.size() == 1 and after.boxes[0].position == [3, 2, 0], "preserves box")
	check(after.required_features == ["voxel_grid", "voxel_height", "ice_floors"], "ice independent suffix")
	check(doc.undo() and doc.export_definition() == before, "one stroke undo")
	check(doc.redo() and doc.export_definition() == after, "redo")
	for tool: String in ["actor", "box", "goal"]:
		check(doc.place(Vector3i(4, 2, 0), tool).ok and doc.definition.features.size() == 2, "entity preserves ice " + tool)
	var restored := Document.new()
	check(restored.load_draft(JSON.parse_string(JSON.stringify(after))).ok, "JSON draft import")
	check(restored.export_definition().features == after.features, "JSON feature equality")
	var repository := Page.Repository.new("user://ice_files_%d" % Time.get_ticks_usec())
	var path: String = repository.directory.path_join("ice.json")
	check(repository.export_level(path, after).ok, "file export")
	var imported: Dictionary = Document.Loader.load_file(path)
	check(imported.ok and restored.load_definition(imported.definition).ok, "file import")
	check(repository.save_draft(after).ok and repository.load_draft().ok, "draft save restore")
	for length: int in range(2, 6):
		for mixed: bool in [false, true]:
			var candidate: Dictionary = after.duplicate(true)
			candidate.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "hazard_jets"].slice(0, length)
			if mixed:
				candidate.required_features.append("spring_walls")
				candidate.features.append({"id": "spring_1", "kind": "spring", "map_id": "main", "position": [0, 0, 0], "direction": "R", "range": 3, "capacity": 1})
			candidate.required_features.append("ice_floors")
			check(restored.load_draft(candidate).ok, "legal prefix with suffixes")
	for variant: int in range(11):
		var bad: Dictionary = after.duplicate(true)
		match variant:
			0: bad.features[0].kind = "lava"
			1: bad.features[0].position = [3, 2, 99]
			2: bad.features[0].position = [3, 2, -1]
			3: bad.features[0].position = [3.5, 2, 0]
			4: bad.features[0].extra = 1
			5: bad.features[0].id = "box_1"
			6: bad.features[0].erase("kind")
			7: bad.required_features.erase("ice_floors")
			8: bad.features = []
			9: bad.required_features = ["voxel_grid", "ice_floors"]
			10: bad.maps[0].voxels.append({"position": [3, 2, 0], "kind": "wall"})
		var snapshot: Dictionary = restored.export_definition()
		check(not restored.load_draft(bad).ok and restored.export_definition() == snapshot, "bad import atomic %d" % variant)
	var incomplete: Dictionary = after.duplicate(true)
	incomplete.maps[0].voxels = []
	check(restored.load_draft(incomplete).ok, "unfinished support allowed in draft")
	doc.new_level(9, 7, false, false, false)
	doc.place(Vector3i(4, 3, 0), "spring")
	check(doc.place(Vector3i(4, 3, 0), "ice").ok and doc.definition.features[0].kind == "ice", "replace spring and wall")
	doc.place(Vector3i(5, 3, 0), "spring")
	check(doc.definition.required_features == ["voxel_grid", "voxel_height", "spring_walls", "ice_floors"], "suffix order")
	check(restored.load_draft(doc.export_definition()).ok, "mixed draft")
	check(doc.place(Vector3i(4, 3, 0), "spring").ok and doc.definition.features[0].kind == "spring", "spring replaces ice")
	doc.new_level(9, 7, false, false, false)
	check(doc.place(Vector3i(4, 3, 1), "ice").ok, "add missing support")
	check(doc.definition.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [4, 3, 0] and v.kind == "stone"), "support stone")
	for tool: String in ["actor", "box", "goal", "rock", "jet", "spring", "ice"]:
		doc.new_level(9, 7, false, false, false)
		doc.place(Vector3i(4, 3, 0), tool)
		var snapshot: Dictionary = doc.export_definition()
		check(not doc.place(Vector3i(4, 3, 1), "ice").ok and doc.export_definition() == snapshot, "reject lower occupancy " + tool)
	doc.new_level(9, 7, false, false, false)
	doc.place(Vector3i(4, 3, 0), "breakable")
	check(doc.place(Vector3i(4, 3, 1), "ice").ok and doc.definition.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [4, 3, 0] and v.kind == "breakable"), "preserve breakable")
	check(doc.place(Vector3i(4, 3, 1), "stone").ok and doc.definition.features.is_empty(), "solid removes ice")
	doc.new_level(24, 24, false, false, false)
	doc.begin_stroke()
	for i: int in range(256):
		check(doc.place(Vector3i(1 + i % 20, 1 + i / 20, 0), "ice").ok, "ice capacity")
	doc.end_stroke()
	var full: Dictionary = doc.export_definition()
	check(not doc.place(Vector3i(21, 21, 0), "ice").ok and doc.export_definition() == full, "ice limit atomic")
	check(restored.load_draft(full).ok, "256 ice draft")
	var page := Page.new()
	page.save_directory = "user://ice_editor_test_%d" % Time.get_ticks_usec()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	check(page._palette_buttons.size() == 33, "eleven cards")
	page._palette_buttons[10].pressed.emit()
	page._grid.stroke_started.emit()
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	page._grid.stroke_ended.emit()
	check(page.document.definition.features[0].kind == "ice", "page tool binding")
	page._grid.painted.emit(Vector3i(4, 3, 0), true)
	check(page.document.definition.features.is_empty(), "page erase")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/库洛笔试/.dev-logs/ice-editor-1280.png")
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	page._grid.painted.emit(Vector3i(5, 3, 0), false)
	await process_frame
	check(page._palette_buttons[10].get_global_rect().end.x <= 1280, "all tools within width")
	check(page._grid.get_global_rect().end.y <= 720 and page._view.get_global_rect().end.y <= 720, "grid and preview within height")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/库洛笔试/.dev-logs/ice-editor-1280.png")
	page.free()
	print("ICE EDITOR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
