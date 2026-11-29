extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("EDITOR FAIL: " + message)
func _initialize() -> void:
	var doc := Document.new()
	check(not doc.paint(Vector3i.ZERO, "box").ok, "uninitialized rejected")
	for size: Vector2i in [Vector2i(4, 4), Vector2i(4, 7), Vector2i(9, 4), Vector2i(9, 7), Vector2i(24, 24)]:
		doc.new_level(size.x, size.y, false, false, false)
		check(doc.validate().ok, "new level valid " + str(size) + str(doc.validate().errors))
		check(doc.is_dirty() and not doc.undo() and not doc.redo(), "new unsaved, empty history")
	var old_id: String = doc.definition.id
	doc.new_level(9, 7, false, false, false)
	check(doc.definition.id != old_id and doc.definition.id.begins_with("custom_"), "unique custom ID")
	var original: Dictionary = doc.export_definition()
	doc.mark_saved()
	check(not doc.is_dirty(), "saved clean")
	check(doc.set_title("  测试关卡  ").ok and doc.definition.title == "测试关卡", "title trimmed")
	check(doc.is_dirty() and doc.undo() and not doc.is_dirty(), "undo to saved is clean")
	check(doc.redo() and doc.is_dirty(), "redo dirty")
	var before: Dictionary = doc.export_definition()
	for title: String in [" ", "a".repeat(41)]: check(not doc.set_title(title).ok, "bad title rejected")
	for pos: Vector3i in [Vector3i(-1, 2, 0), Vector3i(9, 2, 0), Vector3i(2, 7, 0), Vector3i(2, 2, -2), Vector3i(2, 2, 5)]:
		check(not doc.paint(pos, "box").ok, "bounds rejected")
	check(not doc.paint(Vector3i(2, 2, 0), "bad").ok, "unknown tool")
	check(not doc.paint(Vector3i(2, 2, 0), "jet", "X").ok, "bad direction")
	check(not doc.paint(Vector3i(0, 2, 0), "breakable").ok, "breakable border")
	check(doc.export_definition() == before, "all rejects immutable")
	check(doc.undo() and doc.export_definition() == original and not doc.is_dirty(), "rejects add no history")
	check(not doc.undo() and doc.redo(), "redo survives rejects")
	check(doc.set_title(doc.definition.title).ok and not doc.set_title(doc.definition.title).changed, "no-op title")
	var bad: Dictionary = original.duplicate(true)
	bad.boxes = []
	before = doc.export_definition()
	check(not doc.load_definition(bad).ok and doc.export_definition() == before and doc.is_dirty(), "bad import does not pollute")
	check(doc.undo() and not doc.is_dirty(), "bad import preserves history and saved snapshot")
	original.metadata = {"source": {"name": "keep"}}
	check(doc.load_definition(original).ok and not doc.is_dirty(), "legal load saved")
	original.metadata.source.name = "external"
	check(doc.definition.metadata.source.name == "keep", "load deep copy")
	var copy: Dictionary = doc.export_definition()
	copy.maps[0].voxels.clear()
	copy.metadata.source.name = "mutated"
	var public_copy: Dictionary = doc.definition
	public_copy.actors.clear()
	check(doc.validate().ok and doc.definition.metadata.source.name == "keep", "export and public read isolated")
	var cell := Vector3i(4, 3, 0)
	check(doc.paint(cell, "goal").ok and doc.paint(cell, "box").ok, "goal and box coexist")
	check(at(doc.definition.goals, cell) and at(doc.definition.boxes, cell), "both kept")
	check(doc.paint(cell, "actor").ok and doc.definition.actors.size() == 1 and at(doc.definition.goals, cell) and not at(doc.definition.boxes, cell), "actor unique, replaces box, preserves goal")
	check(doc.paint(cell, "actor").ok and doc.definition.actors.is_empty() and not doc.validate().ok, "actor toggle permits incomplete draft")
	check(doc.undo() and doc.paint(cell, "rock").ok, "rock draw")
	check(at(doc.definition.rocks, cell) and not at(doc.definition.goals, cell) and doc.definition.actors.is_empty(), "rock exclusive")
	check(doc.paint(cell, "stone").ok and not doc.definition.has("rocks"), "solid removes entities and unused root")
	check(doc.paint(cell, "stone").ok and not voxel_at(doc.definition, cell), "solid toggle")
	doc.new_level(9, 7, false, false, false)
	before = doc.export_definition()
	check(doc.paint(cell, "breakable").ok and doc.validate().ok, "breakable ability valid")
	check(doc.definition.required_features == ["voxel_grid", "voxel_height", "voxel_collapse"] and doc.definition.initial_inventory.actor_1.wall_bomb == 1, "collapse and default bomb")
	check(doc.undo() and doc.export_definition() == before and doc.redo(), "whole capability snapshot undo redo")
	check(doc.paint(cell, "air").ok and doc.definition.required_features == ["voxel_grid", "voxel_height"] and doc.definition.initial_inventory.actor_1.wall_bomb == 0, "erase removes collapse and bombs")
	check(doc.paint(cell, "rock").ok and doc.validate().ok, "rock valid")
	check(doc.definition.required_features.has("falling_rocks"), "rock ability")
	for direction: String in ["U", "D", "L", "R"]:
		var jet_cell := Vector3i(6, 4, 0)
		check(doc.paint(jet_cell, "jet", direction).ok and doc.validate().ok, "jet direction " + direction + str(doc.validate().errors))
		var jet: Dictionary = doc.definition.hazards[0]
		check(jet.direction == direction and jet.range >= 1 and jet.range <= 8 and voxel_at(doc.definition, jet_cell), "jet anchor and range")
		check(doc.paint(jet_cell, "jet").ok and not doc.definition.has("hazards"), "jet toggles and removes capability")
	check(doc.paint(Vector3i(6, 4, 0), "jet").ok, "jet restored")
	check(doc.paint(cell, "air").ok and doc.definition.rocks.is_empty() and not doc.validate().ok, "jet without rocks invalid, none manufactured")
	check(doc.paint(Vector3i(6, 4, 0), "air").ok and not doc.definition.has("rocks") and not doc.definition.has("hazards") and doc.validate().ok, "air removes jet and anchor")
	doc.new_level(9, 7, false, false, false)
	check(doc.paint(Vector3i(4, 3, 4), "box").ok and not doc.validate().ok, "unsupported entity retained as invalid draft")
	check(doc.undo() and doc.validate().ok, "undo unsupported placement")
	doc.mark_saved()
	for i: int in range(260): doc.set_title("title_%d" % i)
	var count: int = 0
	while doc.undo(): count += 1
	check(count == 256 and doc.is_dirty(), "bounded history does not invent saved state")
	check(doc.redo() and doc.set_title("branch").ok and not doc.redo(), "new command truncates redo")
	check(doc.load_definition(before).ok and not doc.undo() and not doc.redo() and not doc.is_dirty(), "load resets history")
	check(doc.paint(Vector3i(4, 3, 0), "air").ok and not doc.is_dirty() and not doc.undo(), "empty air no-op")
	print("EDITOR_DOCUMENT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
static func at(items: Array, cell: Vector3i) -> bool:
	return items.any(func(e: Dictionary) -> bool: return e.position == [cell.x, cell.y, cell.z])
static func voxel_at(data: Dictionary, cell: Vector3i) -> bool:
	return at(data.maps[0].voxels, cell)
