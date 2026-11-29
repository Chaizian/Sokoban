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
		printerr("FREEZE EDITOR FAIL: " + message)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	check(not before.required_features.has("ice_elements") and not before.boxes[0].has("element"), "legacy box unchanged")
	doc.begin_stroke()
	check(doc.place(Vector3i(4, 3, 0), "ice_box").ok, "fire box brush")
	check(not doc.place(Vector3i(4, 3, 0), "ice_box").changed, "idempotent fire placement")
	check(doc.place(Vector3i(5, 3, -1), "pond").ok, "frost support brush")
	check(doc.place(Vector3i(6, 4, 0), "goal").ok, "fire box matching goal")
	doc.end_stroke()
	var fire: Dictionary = doc.export_definition()
	check(fire.required_features == ["voxel_grid", "voxel_height", "ice_elements"], "fire suffix with height")
	check(fire.boxes.back().element == "ice", "fire element serialized")
	check(doc.undo() and doc.definition == before, "stroke undo")
	check(doc.redo() and doc.definition == fire, "stroke redo")
	var restored := Document.new()
	check(restored.load_draft(JSON.parse_string(JSON.stringify(fire))).ok and Codec.canonical(restored.definition) == Codec.canonical(fire), "draft JSON roundtrip")
	check(restored.validate().ok, "playable roundtrip")
	var snapshot: Dictionary = restored.definition
	for variant: int in range(5):
		var bad: Dictionary = fire.duplicate(true)
		match variant:
			0: bad.required_features.erase("ice_elements")
			1: bad.required_features.append("ice_elements")
			2: bad.boxes.back().element = "snow"
			3: bad.maps[0].voxels.back().extra = true
			4: bad.required_features.erase("voxel_height")
		check(not restored.load_draft(bad).ok and restored.definition == snapshot, "bad draft atomic %d" % variant)
	var ordinary: Dictionary = before.duplicate(true)
	ordinary.required_features.append("ice_elements")
	ordinary.boxes[0].element = "none"
	for voxel: Dictionary in ordinary.maps[0].voxels:
		if voxel.position == [5, 3, -1]: voxel.kind = "glacier"
	check(restored.load_definition(ordinary).ok, "glacier JSON import")
	check(restored.place(Vector3i(5, 3, -1), "stone").ok and restored.validate().ok, "remove last ice content")
	check(not restored.definition.required_features.has("ice_elements") and not restored.definition.boxes[0].has("element"), "default fields cleaned")
	check(restored.undo() and restored.definition.boxes[0].element == "none" and restored.redo(), "cleanup history")
	print("FREEZE_EDITOR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
