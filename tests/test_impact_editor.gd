extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("IMPACT EDITOR FAIL: " + message)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var doc := Document.new()
	check(not doc.set_impact_enabled(true).ok, "uninitialized document")
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	check(doc.set_impact_enabled(true).changed, "enable transaction")
	var enabled: Dictionary = doc.export_definition()
	check(enabled.required_features == ["voxel_grid", "voxel_height", "voxel_collapse", "impact_breaking"], "empty map complete prefix")
	check(enabled.initial_inventory.actor_1.wall_bomb == 0, "no free bombs")
	check(not doc.set_impact_enabled(true).changed, "idempotent enable")
	check(doc.undo() and doc.definition == before, "single undo despite repeated enable")
	check(doc.redo() and doc.definition == enabled, "full redo")
	check(doc.set_impact_enabled(false).changed and doc.definition == before, "disable normalizes unused collapse")
	check(doc.undo() and doc.definition == enabled, "disable undo")
	var restored := Document.new()
	check(restored.load_draft(JSON.parse_string(JSON.stringify(enabled))).ok and Codec.canonical(restored.definition) == Codec.canonical(enabled), "JSON empty draft roundtrip")
	check(restored.set_title("撞击草稿").ok and restored.definition.required_features == enabled.required_features, "unrelated edit preserves flag")
	var empty: Dictionary = enabled.duplicate(true)
	empty.actors = []
	empty.boxes = []
	empty.goals = []
	check(restored.load_draft(empty).ok and restored.export_definition().required_features == enabled.required_features, "incomplete draft retains flag")
	var snapshot: Dictionary = restored.definition
	for caps: Array in [
		["voxel_grid", "voxel_height", "impact_breaking"],
		["voxel_grid", "voxel_collapse", "impact_breaking"],
		["voxel_grid", "voxel_height", "impact_breaking", "voxel_collapse"],
		["voxel_grid", "voxel_height", "voxel_collapse", "impact_breaking", "impact_breaking"],
		["voxel_grid", "voxel_height", "voxel_collapse", "voxel_collapse", "impact_breaking"],
		["voxel_grid", "voxel_height", "voxel_collapse", "unknown", "impact_breaking"],
		["impact_breaking"], []]:
		var bad: Dictionary = enabled.duplicate(true)
		bad.required_features = caps
		check(not restored.load_draft(bad).ok and restored.definition == snapshot, "invalid capabilities atomic: " + str(caps))
	doc.new_level(9, 7, false, false, false)
	doc.place(Vector3i(4, 3, 0), "breakable")
	var breakable: Dictionary = doc.definition
	breakable.initial_inventory.actor_1.wall_bomb = 3
	check(doc.load_draft(breakable).ok, "nonzero inventory fixture")
	doc.set_impact_enabled(true)
	check(doc.definition.initial_inventory.actor_1.wall_bomb == 3, "existing inventory retained")
	doc.set_impact_enabled(false)
	check(doc.definition.required_features == ["voxel_grid", "voxel_height", "voxel_collapse"] and doc.definition.initial_inventory.actor_1.wall_bomb == 3, "disable retains map collapse and inventory")
	doc.new_level(9, 7, false, false, false)
	doc.place(Vector3i(0, 1, 0), "spring")
	doc.place(Vector3i(4, 3, 0), "ice")
	doc.place(Vector3i(5, 3, 0), "portal")
	doc.place(Vector3i(6, 3, 0), "glue", "R", 3, 1, "pair_a", "bond", 4)
	doc.set_impact_enabled(true)
	var combined: Dictionary = doc.definition
	check(combined.required_features == ["voxel_grid", "voxel_height", "voxel_collapse", "spring_walls", "ice_floors", "portal_tiles", "glue_boxes", "impact_breaking"], "all independent suffixes ordered")
	check(restored.load_draft(JSON.parse_string(JSON.stringify(combined))).ok and Codec.canonical(restored.definition) == Codec.canonical(combined), "combined JSON draft roundtrip includes timed glue")
	doc.place(Vector3i(2, 4, 1), "rock")
	doc.place(Vector3i(7, 4, 0), "jet")
	check(doc.definition.required_features == ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "hazard_jets", "spring_walls", "ice_floors", "portal_tiles", "glue_boxes", "impact_breaking"], "full base prefix before suffixes")
	check(restored.load_draft(doc.definition).ok, "full prefix draft accepted")
	var bad_order: Dictionary = combined.duplicate(true)
	bad_order.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "spring_walls", "ice_floors", "portal_tiles", "impact_breaking", "glue_boxes"]
	check(not restored.load_draft(bad_order).ok, "impact strictly last")
	bad_order = combined.duplicate(true)
	bad_order.required_features.insert(3, "glue_boxes")
	check(not restored.load_draft(bad_order).ok, "duplicate earlier suffix rejected")
	# 公共Loader已支持时覆盖正式导入/导出；未支持时明确交接阻断，不改core。
	var loaded: Dictionary = Document.Loader.validate(enabled)
	check(loaded.ok, "public Loader accepts impact (integration dependency)")
	if loaded.ok:
		check(restored.load_definition(JSON.parse_string(JSON.stringify(enabled))).ok and Codec.canonical(restored.definition) == Codec.canonical(enabled), "playable JSON roundtrip")
	var page := Page.new()
	page.save_directory = "user://impact_editor_%d" % Time.get_ticks_usec()
	root.add_child(page)
	await process_frame
	var toggle: CheckButton = page._impact_enabled
	check(toggle.text == "撞击破坏可破坏体素" and not toggle.get_parent().visible, "advanced collapsed control")
	check(toggle.tooltip_text.contains("至少下落1格") and toggle.tooltip_text.contains("普通行走"), "tooltip explains contact limits")
	var page_before: Dictionary = page.document.definition
	toggle.button_pressed = true
	check(page.document.definition.required_features.has("impact_breaking") and page.document.definition.initial_inventory.actor_1.wall_bomb == 0, "real toggled binding")
	page._refresh()
	page._refresh()
	check(page.document.undo() and page.document.definition == page_before, "refresh creates no history")
	page._refresh()
	check(not toggle.button_pressed and not page.document.undo(), "undo refresh sync no transaction")
	check(page.document.redo(), "page redo")
	page._refresh()
	check(toggle.button_pressed, "redo refresh sync")
	toggle.button_pressed = false
	check(not page.document.definition.required_features.has("impact_breaking"), "real disable binding")
	check(page._palette_buttons.size() == 33, "no extra brushes")
	page.free()
	print("IMPACT EDITOR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
