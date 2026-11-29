extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIRE EDITOR FAIL: " + message)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	check(not before.required_features.has("fire_elements") and not before.boxes[0].has("element"), "legacy box unchanged")
	doc.begin_stroke()
	check(doc.place(Vector3i(4, 3, 0), "fire_box").ok, "fire box brush")
	check(not doc.place(Vector3i(4, 3, 0), "fire_box").changed, "idempotent fire placement")
	check(doc.place(Vector3i(5, 3, -1), "frost").ok, "frost support brush")
	check(doc.place(Vector3i(6, 4, 0), "goal").ok, "fire box matching goal")
	doc.end_stroke()
	var fire: Dictionary = doc.export_definition()
	check(fire.required_features == ["voxel_grid", "voxel_height", "fire_elements"], "fire suffix with height")
	check(fire.boxes.back().element == "fire", "fire element serialized")
	check(doc.undo() and doc.definition == before, "stroke undo")
	check(doc.redo() and doc.definition == fire, "stroke redo")
	var restored := Document.new()
	check(restored.load_draft(JSON.parse_string(JSON.stringify(fire))).ok and Codec.canonical(restored.definition) == Codec.canonical(fire), "draft JSON roundtrip")
	var snapshot: Dictionary = restored.definition
	for variant: int in range(12):
		var bad: Dictionary = fire.duplicate(true)
		match variant:
			0: bad.boxes.back().element = "ice"
			1: bad.boxes.back().element = 1
			2: bad.boxes.back().element = null
			3: bad.required_features.erase("fire_elements")
			4: bad.required_features.erase("voxel_height")
			5: bad.required_features.append("fire_elements")
			6: bad.required_features = ["voxel_grid", "fire_elements", "voxel_height"]
			7: bad.boxes.back().extra = true
			8: bad.maps[0].voxels.back().position = [5, 3, -1.5]
			9: bad.maps[0].voxels.back().kind = "fire"
			10:
				bad.boxes.back().erase("element")
				bad.maps[0].voxels.back().kind = "stone"
			11: bad.maps[0].voxels.back().position = [99, 3, -1]
		check(not restored.load_draft(bad).ok and restored.definition == snapshot, "invalid draft atomic %d" % variant)
	var explicit_none: Dictionary = before.duplicate(true)
	explicit_none.boxes[0].element = "none"
	check(restored.load_draft(explicit_none).ok, "explicit none accepted without fire capability")
	var ordinary: Dictionary = before.duplicate(true)
	ordinary.required_features = ["voxel_grid", "voxel_height", "fire_elements"]
	ordinary.boxes[0].element = "none"
	for voxel: Dictionary in ordinary.maps[0].voxels:
		if voxel.position == [5, 3, -1]: voxel.kind = "frost"
	var cleanup := Document.new()
	check(cleanup.load_definition(ordinary).ok, "explicit none plus frost imports")
	check(cleanup.place(Vector3i(5, 3, -1), "stone").ok and cleanup.validate().ok, "last frost removal stays publicly valid")
	check(not cleanup.definition.required_features.has("fire_elements") and not cleanup.definition.boxes[0].has("element"), "unused none field removed with capability")
	check(cleanup.undo() and cleanup.validate().ok and cleanup.definition.boxes[0].element == "none", "undo restores valid explicit none and frost")
	check(cleanup.redo() and cleanup.validate().ok, "redo remains playable")
	var capacity_doc := Document.new()
	capacity_doc.new_level(24, 24, false, false, false)
	for i: int in range(11): check(capacity_doc.place(Vector3i(2 + i, 5, 0), "fire_box").ok, "fire capacity slot")
	var full: Dictionary = capacity_doc.definition
	check(not capacity_doc.place(Vector3i(15, 5, 0), "fire_box").ok and capacity_doc.definition == full, "capacity failure atomic")
	check(Page.TOOLS.size() == 33 and Page.TOOLS[15] == "frost" and Page.TOOLS[16] == "fire_box", "appended tools stable indices")
	print("FIRE_EDITOR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
