extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PORTAL EDITOR FAIL: " + message)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	doc.begin_stroke()
	check(doc.place(Vector3i(3, 2, 0), "portal").ok, "default portal")
	check(not doc.place(Vector3i(3, 2, 0), "portal").changed, "idempotent")
	var single: Dictionary = doc.export_definition()
	check(single.features[0].pair_id == "pair_a" and single.boxes == before.boxes, "pair default and box preserved")
	check(doc.place(Vector3i(4, 3, 1), "portal").ok, "cross height same map")
	doc.end_stroke()
	var paired: Dictionary = doc.export_definition()
	check(paired.required_features == ["voxel_grid", "voxel_height", "portal_tiles"], "independent suffix")
	check(doc.undo() and doc.export_definition() == before, "whole stroke undo")
	check(doc.redo() and doc.export_definition() == paired, "whole stroke redo")
	var restored := Document.new()
	check(restored.load_draft(single).ok, "single endpoint draft")
	check(restored.load_draft(JSON.parse_string(JSON.stringify(paired))).ok and restored.definition.features == paired.features, "JSON draft roundtrip")
	check(not Document.Loader.validate(single).ok, "single endpoint not playable")
	check(Document.Loader.validate(paired).ok, "pair playable")
	var repository := Page.Repository.new("user://portal_editor_files_%d" % Time.get_ticks_usec())
	check(repository.save_draft(single).ok and repository.load_draft().ok, "single draft disk roundtrip")
	var path: String = repository.directory.path_join("portal.json")
	check(repository.export_level(path, paired).ok, "export paired file")
	var imported: Dictionary = Document.Loader.load_file(path)
	check(imported.ok and restored.load_definition(imported.definition).ok, "import paired file")
	check(not repository.export_level(path, single).ok and Document.Loader.load_file(path).ok, "invalid export preserves valid file")
	check(doc.place(Vector3i(5, 3, 0), "portal", "R", 3, 1, "pair_b").ok, "new pair")
	check(doc.definition.features[0].pair_id == "pair_a" and doc.definition.features[1].pair_id == "pair_a", "new pair leaves old endpoints")
	check(doc.place(Vector3i(5, 3, 0), "portal", "R", 3, 1, "pair_c").changed and doc.definition.features[2].pair_id == "pair_c", "edit only targeted pair")
	for tool: String in ["actor", "box", "goal"]:
		check(doc.place(Vector3i(5, 3, 0), tool).ok and doc.definition.features.size() == 3, "coexists " + tool)
	for pair: Variant in ["", "../bad", "UPPER", "空", "a b", "a".repeat(65), 1, null]:
		var bad: Dictionary = paired.duplicate(true)
		bad.features[0].pair_id = pair
		var snapshot: Dictionary = restored.export_definition()
		check(not restored.load_draft(bad).ok and restored.export_definition() == snapshot, "reject malicious pair")
	for length: int in range(2, 6):
		for mask: int in range(4):
			var candidate: Dictionary = paired.duplicate(true)
			candidate.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "hazard_jets"].slice(0, length)
			if mask & 1:
				candidate.required_features.append("spring_walls")
				candidate.features.append({"id": "spring_1", "kind": "spring", "map_id": "main", "position": [0, 0, 0], "direction": "R", "range": 3, "capacity": 1})
			if mask & 2:
				candidate.required_features.append("ice_floors")
				candidate.features.append({"id": "ice_1", "kind": "ice", "map_id": "main", "position": [5, 4, 0]})
			candidate.required_features.append("portal_tiles")
			check(restored.load_draft(candidate).ok, "legal suffix combination")
	var unfinished: Dictionary = single.duplicate(true)
	unfinished.maps[0].voxels = []
	check(restored.load_draft(unfinished).ok, "unfinished support draft")
	for variant: int in range(8):
		var bad: Dictionary = paired.duplicate(true)
		match variant:
			0: bad.features[0].extra = 1
			1: bad.features[0].erase("pair_id")
			2: bad.features[0].id = "box_1"
			3: bad.features[0].position = [3, 2, 99]
			4: bad.required_features.erase("portal_tiles")
			5: bad.features = []
			6: bad.features[1].position = bad.features[0].position.duplicate()
			7: bad.features[0].map_id = "other"
		check(not restored.load_draft(bad).ok, "reject bad draft %d" % variant)
	for tool: String in ["ice", "spring", "jet", "wall"]:
		doc.new_level(9, 7, false, false, false)
		doc.place(Vector3i(4, 3, 0), tool)
		check(doc.place(Vector3i(4, 3, 0), "portal").ok and doc.definition.features.size() == 1 and doc.definition.features[0].kind == "portal" and not doc.definition.has("hazards"), "portal replaces " + tool)
		check(doc.place(Vector3i(4, 3, 0), tool).ok and not doc.definition.features.any(func(e: Dictionary) -> bool: return e.kind == "portal"), "replace portal " + tool)
	doc.new_level(9, 7, false, false, false)
	doc.place(Vector3i(4, 3, 0), "portal")
	check(doc.place(Vector3i(4, 3, 0), "air").ok and doc.definition.features.is_empty() and not doc.definition.required_features.has("portal_tiles"), "erase clears suffix")
	doc.place(Vector3i(4, 3, 0), "actor")
	var snapshot: Dictionary = doc.export_definition()
	check(not doc.place(Vector3i(4, 3, 1), "portal").ok and doc.export_definition() == snapshot, "lower occupancy protected")
	check(not doc.place(Vector3i(4, 3, 0), "portal", "R", 3, 1, "../bad").ok and doc.export_definition() == snapshot, "invalid pair brush atomic")
	doc.new_level(24, 24, false, false, false)
	for i: int in range(16): check(doc.place(Vector3i(i + 1, 3, 0), "portal").ok, "16 endpoint budget")
	snapshot = doc.export_definition()
	check(not doc.place(Vector3i(18, 3, 0), "portal").ok and doc.export_definition() == snapshot, "17th endpoint rejected")
	check(restored.load_draft(snapshot).ok, "unpaired many endpoint draft")
	var page := Page.new()
	page.save_directory = "user://portal_page_%d" % Time.get_ticks_usec()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	check(page._palette_buttons.size() == 33 and not page._portal_fields.visible, "12 cards and hidden pair field")
	page._palette_buttons[11].pressed.emit()
	check(page._portal_fields.visible and page._portal_pair.text == "pair_a", "portal exposes default pair")
	page._portal_pair.text = "pair_b"
	page._grid.stroke_started.emit()
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	page._grid.painted.emit(Vector3i(5, 3, 0), false)
	page._grid.stroke_ended.emit()
	check(page.document.definition.features.size() == 2 and page.document.definition.features[0].pair_id == "pair_b", "real page pair binding")
	check(page._status.text.contains("2个端点"), "pair requirement status")
	await process_frame
	check(page._palette_buttons[11].get_global_rect().end.x <= 1280 and page._view.get_global_rect().end.y <= 720, "compact layout")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/库洛笔试/.dev-logs/portal-editor-1280.png")
	page._grid.painted.emit(Vector3i(4, 3, 0), true)
	check(page.document.definition.features.size() == 1, "right erase")
	page.free()
	print("PORTAL EDITOR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
