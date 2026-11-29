extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GLUE EDITOR FAIL: " + message)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	doc.begin_stroke()
	for mode: String in ["bond", "anchor"]:
		for direction: String in ["U", "D", "L", "R"]:
			check(doc.place(Vector3i(4, 3, 0), "glue", direction, 3, 1, "pair_a", mode).ok, "mode/direction brush")
			check(not doc.place(Vector3i(4, 3, 0), "glue", direction, 3, 1, "pair_a", mode).changed, "idempotent place")
			check(not doc.paint(Vector3i(4, 3, 0), "glue", direction, 3, 1, "pair_a", mode).changed, "idempotent paint")
			check(doc.definition.features[0].mode == mode and doc.definition.features[0].direction == direction, "parameters bound")
	check(doc.place(Vector3i(5, 3, 0), "glue").ok, "default bond")
	doc.end_stroke()
	var glued: Dictionary = doc.export_definition()
	check(glued.required_features == ["voxel_grid", "voxel_height", "glue_boxes"], "independent glue suffix")
	check(doc.undo() and doc.export_definition() == before, "whole stroke undo")
	check(doc.redo() and doc.export_definition() == glued, "whole stroke redo")
	var restored := Document.new()
	check(restored.load_draft(JSON.parse_string(JSON.stringify(glued))).ok and restored.definition.features == glued.features, "JSON draft roundtrip")
	var restored_snapshot: Dictionary = restored.export_definition()
	for variant: int in range(15):
		var bad: Dictionary = glued.duplicate(true)
		match variant:
			0: bad.features[0].mode = "invalid"
			1: bad.features[0].mode = 1
			2: bad.features[0].erase("mode")
			3: bad.features[0].extra = true
			4: bad.features[0].direction = "UP"
			5: bad.features[0].position = [4, 3, 99]
			6: bad.features[0].id = "box_1"
			7: bad.features[0].map_id = "other"
			8: bad.required_features.erase("glue_boxes")
			9: bad.features = []
			10: bad.features[1].position = bad.features[0].position.duplicate()
			11: bad.features[0].kind = "unknown"
			12: bad.maps[0].voxels = []
			13: bad.required_features = ["voxel_grid", "glue_boxes"]
			14: bad.features[0].position = [4.5, 3, 0]
		check(not restored.load_draft(bad).ok and restored.definition == restored_snapshot, "atomic invalid draft %d" % variant)
	for tool: String in ["spring", "jet", "ice", "portal"]:
		doc.new_level(9, 7, false, false, false)
		doc.place(Vector3i(4, 3, 0), tool)
		check(doc.place(Vector3i(4, 3, 0), "glue").ok and doc.definition.features.size() == 1 and doc.definition.features[0].kind == "glue" and not doc.definition.has("hazards"), "glue replaces " + tool)
		check(doc.place(Vector3i(4, 3, 0), tool).ok and not doc.definition.required_features.has("glue_boxes"), "reverse replacement " + tool)
	doc.new_level(9, 7, false, false, false)
	doc.place(Vector3i(4, 3, 0), "stone")
	doc.place(Vector3i(4, 3, 0), "glue")
	check(doc.definition.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [4, 3, 0] and v.kind == "stone"), "stone anchor preserved")
	check(doc.place(Vector3i(4, 3, 0), "air").ok and doc.definition.features.is_empty() and not doc.definition.required_features.has("glue_boxes"), "erase removes glue/suffix")
	var snapshot: Dictionary = doc.export_definition()
	check(not doc.place(Vector3i(4, 3, 0), "glue", "R", 3, 1, "pair_a", "bad").ok and doc.definition == snapshot, "invalid brush atomic")
	doc.new_level(24, 24, false, false, false)
	for i: int in range(16): check(doc.place(Vector3i(i + 1, 3, 0), "glue").ok, "16 glue budget")
	snapshot = doc.export_definition()
	check(not doc.place(Vector3i(18, 3, 0), "glue").ok and doc.definition == snapshot, "17th rejected")
	check(restored.load_draft(snapshot).ok, "16 draft accepted")
	var too_many: Dictionary = snapshot.duplicate(true)
	var extra: Dictionary = too_many.features[0].duplicate(true)
	extra.id = "glue_extra"
	extra.position = [18, 3, 0]
	too_many.features.append(extra)
	too_many.maps[0].voxels.append({"position": [18, 3, 0], "kind": "wall"})
	check(not restored.load_draft(too_many).ok, "17 draft rejected")
	doc.new_level(9, 7, false, false, false)
	doc.place(Vector3i(0, 1, 0), "spring")
	doc.place(Vector3i(4, 3, 0), "ice")
	doc.place(Vector3i(5, 3, 0), "portal", "R", 3, 1, "pair_z")
	doc.place(Vector3i(6, 3, 0), "glue")
	check(doc.definition.required_features == ["voxel_grid", "voxel_height", "spring_walls", "ice_floors", "portal_tiles", "glue_boxes"], "ordered independent suffixes")
	check(restored.load_draft(doc.definition).ok, "combined draft")
	var reordered: Dictionary = doc.definition
	reordered.required_features = ["voxel_grid", "voxel_height", "glue_boxes", "spring_walls", "ice_floors", "portal_tiles"]
	check(not restored.load_draft(reordered).ok, "glue must be last suffix")
	var overlap: Dictionary = glued.duplicate(true)
	overlap.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "hazard_jets", "glue_boxes"]
	overlap.rocks = []
	overlap.hazards = [{"id": "jet_x", "map_id": "main", "position": [4, 3, 0], "direction": "R", "range": 2}]
	check(not restored.load_draft(overlap).ok, "draft hazard overlap")
	var playable := Document.new()
	check(playable.load_definition(glued).ok, "loader import glue")
	var repository := Page.Repository.new("user://glue_editor_files_%d" % Time.get_ticks_usec())
	check(repository.save_draft(glued).ok and repository.load_draft().ok, "draft disk roundtrip")
	var path: String = repository.directory.path_join("glue.json")
	check(repository.export_level(path, glued).ok and Document.Loader.load_file(path).ok, "JSON export/import via loader")
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280,720)
	var page := Page.new()
	page.save_directory = "user://glue_page_%d" % Time.get_ticks_usec()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	# 此用例验证旧版固定胶创作；新版自动胶由automatic专项覆盖。
	page.document.new_level(9, 7, false, false, false)
	page._refresh()
	page._palette_buttons[12].pressed.emit()
	check(not page._palette_buttons[32].visible, "legacy hides unsupported automatic split tool")
	check(page._palette_buttons.size() == 33 and page._glue_fields.visible and not page._spring_fields.visible and not page._portal_fields.visible, "13 cards/contextual mode")
	check(page._glue_mode.get_item_text(0) == "组合胶台" and page._glue_mode.get_item_text(1) == "固定粘胶墙", "mode labels")
	page._glue_mode.select(1)
	page._direction.select(2)
	page._grid.stroke_started.emit()
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	page._grid.painted.emit(Vector3i(5, 3, 0), false)
	page._grid.stroke_ended.emit()
	check(page.document.definition.features.size() == 2 and page.document.definition.features[0].mode == "anchor" and page.document.definition.features[0].direction == "L", "real page controls bound")
	page._glue_mode.select(0)
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	check(page.document.definition.features[0].mode == "bond", "real page mode update")
	await process_frame
	await process_frame
	for button: Button in page._palette_buttons:
		check(button.get_global_rect().end.x <= 1280, "palette within 1280")
	print("GLUE_LAYOUT root=",root.size," page=",page.size," properties=",page._properties_panel.get_global_rect()," grid=",page._grid.get_parent().get_global_rect())
	check(page._properties_panel.get_global_rect().end.y <= 720 and page._grid.get_parent().get_global_rect().end.y <= 720, "canvas and property viewport within 720")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/库洛笔试/.dev-logs/glue-editor-1280.png")
	page._grid.painted.emit(Vector3i(4, 3, 0), true)
	check(page.document.definition.features.size() == 1, "real erase")
	page.free()
	print("GLUE EDITOR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
