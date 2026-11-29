extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SPRING EDITOR FAIL: " + message)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	doc.begin_stroke()
	check(doc.place(Vector3i(4, 3, 0), "spring", "U", 7, 2).ok, "spring brush")
	check(not doc.place(Vector3i(4, 3, 0), "spring", "U", 7, 2).changed, "idempotent")
	check(doc.place(Vector3i(5, 3, 0), "spring").ok, "defaults")
	doc.end_stroke()
	var after: Dictionary = doc.export_definition()
	check(after.required_features == ["voxel_grid", "voxel_height", "spring_walls"], "independent suffix")
	check(after.features[0].range == 7 and after.features[0].capacity == 2 and after.features[0].direction == "U", "properties")
	check(after.features[1].range == 3 and after.features[1].capacity == 1, "default properties")
	check(after.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [4, 3, 0] and v.kind == "wall"), "automatic wall anchor")
	check(doc.undo() and doc.export_definition() == before, "one stroke undo")
	check(doc.redo() and doc.export_definition() == after, "redo")
	var restored := Document.new()
	var loaded: Dictionary = restored.load_draft(JSON.parse_string(JSON.stringify(after)))
	if not loaded.ok: printerr(loaded)

	check(loaded.ok and Document.Loader.validate(restored.export_definition()).ok and JSON.stringify(JSON.parse_string(JSON.stringify(restored.export_definition()))) == JSON.stringify(JSON.parse_string(JSON.stringify(after))), "draft JSON roundtrip")
	check(restored.load_definition(after).ok, "playable loader roundtrip")
	var repository := Page.Repository.new("user://spring_editor_files_%d" % Time.get_ticks_usec())
	var export_path: String = repository.directory.path_join("spring.json")
	check(repository.export_level(export_path, after).ok, "file export")
	var imported: Dictionary = Document.Loader.load_file(export_path)
	check(imported.ok and restored.load_definition(imported.definition).ok, "file import")
	check(repository.save_draft(after).ok and repository.load_draft().ok, "draft repository roundtrip")
	for length: int in range(2, 6):
		var candidate: Dictionary = after.duplicate(true)
		candidate.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "hazard_jets"].slice(0, length)
		candidate.required_features.append("spring_walls")
		check(restored.load_draft(candidate).ok, "legal prefix %d" % length)
	var incomplete: Dictionary = after.duplicate(true)
	incomplete.actors = []
	incomplete.boxes = []
	incomplete.goals = []
	check(restored.load_draft(incomplete).ok, "incomplete draft accepted")
	check(doc.place(Vector3i(4, 3, 0), "spring", "L", 12, 12).changed, "update properties")
	check(doc.place(Vector3i(4, 3, 0), "jet").ok and doc.definition.features.size() == 1, "jet replaces spring")
	check(doc.place(Vector3i(4, 3, 0), "spring").ok and not doc.definition.has("hazards"), "spring replaces jet")
	check(doc.place(Vector3i(4, 3, 0), "air").ok and doc.place(Vector3i(5, 3, 0), "air").ok, "erase")
	check(doc.definition.features == [] and not doc.definition.required_features.has("spring_walls"), "erase suffix")
	for field: String in ["range", "capacity", "kind", "direction", "position", "id", "extra"]:
		var bad: Dictionary = after.duplicate(true)
		bad.features[0][field] = {"range": 0, "capacity": 13, "kind": "jet", "direction": "X", "position": [99, 3, 0], "id": "box_1", "extra": true}[field]
		var snapshot: Dictionary = restored.export_definition()
		check(not restored.load_draft(bad).ok and restored.export_definition() == snapshot, "reject " + field)
	for variant: int in range(6):
		var bad: Dictionary = after.duplicate(true)
		match variant:
			0: bad.features[1].position = bad.features[0].position.duplicate()
			1: bad.required_features.erase("spring_walls")
			2: bad.features = []
			3: bad.features[0].erase("capacity")
			4: bad.features[0].range = 1.5
			5: bad.maps[0].voxels = bad.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [4, 3, 0])
		check(not restored.load_draft(bad).ok, "reject malformed variant %d" % variant)
	var bad: Dictionary = after.duplicate(true)
	for i: int in range(15):
		var entity: Dictionary = after.features[0].duplicate(true)
		entity.id = "spring_extra_%d" % i
		bad.features.append(entity)
	check(not restored.load_draft(bad).ok, "count limit")
	doc.new_level(9, 7, false, false, false)
	doc.place(Vector3i(4, 3, 0), "stone")
	doc.paint(Vector3i(4, 3, 0), "spring")
	check(doc.definition.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [4, 3, 0] and v.kind == "stone"), "preserve stone anchor")
	check(doc.paint(Vector3i(4, 3, 0), "spring").ok and doc.definition.features.is_empty(), "legacy paint toggles")
	var snapshot: Dictionary = doc.export_definition()
	check(not doc.place(Vector3i(4, 3, 0), "spring", "R", 13, 1).ok and doc.export_definition() == snapshot, "bad brush atomic")
	var page := Page.new()
	page.save_directory = "user://spring_editor_test_%d" % Time.get_ticks_usec()
	root.add_child(page)
	await process_frame
	await process_frame
	check(page._palette_buttons.size() == 33, "ten palette tools")
	page._palette_buttons[9].pressed.emit()
	page._direction.select(3)
	page._spring_range.value = 9
	page._spring_capacity.value = 4
	page._grid.stroke_started.emit()
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	page._grid.stroke_ended.emit()
	check(page.document.definition.features.size() == 1 and page.document.definition.features[0].range == 9 and page.document.definition.features[0].capacity == 4 and page.document.definition.features[0].direction == "U", "real page tool bindings")
	page._grid.painted.emit(Vector3i(4, 3, 0), true)
	check(page.document.definition.features.is_empty(), "page right erase")
	page.free()
	print("SPRING EDITOR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
