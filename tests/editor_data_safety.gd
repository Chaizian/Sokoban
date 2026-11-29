extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Repository = preload("res://scripts/editor/editor_repository.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	var document := Document.new()
	document.new_level(9, 7, false, false, false)
	var original: Dictionary = document.export_definition()
	document.paint(Vector3i(7, 5, 0), "air")
	var unfinished: Dictionary = document.export_definition()
	check(not document.validate().ok, "missing goal is incomplete")
	check(document.load_draft(unfinished).ok and not document.is_dirty(), "incomplete draft can be restored safely")
	var before: String = Codec.canonical(document.export_definition())
	for field: String in ["maps", "actors", "boxes", "initial_inventory", "title"]:
		var bad: Dictionary = unfinished.duplicate(true)
		bad[field] = null
		check(not document.load_draft(bad).ok and Codec.canonical(document.export_definition()) == before, "bad draft field rejected without pollution: " + field)
	var fractional: Dictionary = unfinished.duplicate(true)
	fractional.boxes[0].position[0] = 3.5
	check(not document.load_draft(fractional).ok, "fractional draft coordinates rejected")
	var classic: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	check(document.load_definition(classic).ok and Codec.content_hash(document.export_definition()) == Codec.content_hash(classic), "classic import preserves original movement capabilities and content identity")
	check(document.load_definition(original).ok, "valid document loads")
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(original))
	check(document.load_definition(parsed).ok, "JSON roundtrip loads")
	check(document.paint(Vector3i(3, 2, 0), "box").ok and document.export_definition().boxes.is_empty(), "painting same imported box toggles without duplicate coordinates")
	for index: int in range(12):
		check(document.paint(Vector3i(1 + index % 6, 1 + index / 6, 0), "box").ok, "paint within box budget")
	var capped: String = Codec.canonical(document.export_definition())
	check(not document.paint(Vector3i(1, 3, 0), "box").ok and Codec.canonical(document.export_definition()) == capped, "thirteenth box rejected without changing draft")
	check(document.load_definition(original).ok and document.make_copy().ok and document.export_definition().id != original.id and document.is_dirty(), "save-as identity creates dirty independent copy")
	check(document.undo() and document.export_definition().id == original.id, "copy identity is undoable")
	var path: String = ProjectSettings.globalize_path("res://../.dev-logs/editor_safety_%d" % Time.get_ticks_usec())
	var repository := Repository.new(path)
	var over_limit: Dictionary = original.duplicate(true)
	for index: int in range(12):
		var box: Dictionary = original.boxes[0].duplicate(true)
		box.id = "extra_%d" % index
		over_limit.boxes.append(box)
	check(not repository.save_draft(over_limit).ok, "repository cannot report saved draft that cannot be restored")
	check(repository.save_draft(original).ok, "first draft save")
	var second: Dictionary = original.duplicate(true)
	second.title = "第二版"
	check(repository.save_draft(second).ok, "second draft save replaces atomically")
	var draft_path: String = path.path_join("draft.json")
	_write(draft_path, "{broken")
	var recovered: Dictionary = repository.load_draft()
	check(recovered.ok and recovered.recovered and Codec.canonical(recovered.definition) == Codec.canonical(original), "bad main draft recovers last valid backup")
	check(repository.save_draft(second).ok and Codec.canonical(JSON.parse_string(FileAccess.get_file_as_string(draft_path + ".bak"))) == Codec.canonical(original), "bad main never overwrites good backup")
	var future: String = JSON.stringify({"schema_version": 99})
	_write(draft_path, future)
	check(not repository.save_draft(original).ok and FileAccess.get_file_as_string(draft_path) == future, "future draft remains untouched")
	future = JSON.stringify({"schema_version": 3, "ruleset": "sokoban", "rules_version": 3})
	_write(draft_path, future)
	check(not repository.save_draft(original).ok and FileAccess.get_file_as_string(draft_path) == future, "future rule version remains untouched even with current schema")
	check(repository.save_level(original).ok and repository.list_levels().entries.size() == 1, "playable level has separate list")
	_write(path.path_join("levels/wrong_name.json"), JSON.stringify(original))
	check(not repository.list_levels().ok and repository.list_levels().entries.size() == 1, "mismatched file ID cannot alias or delete a different custom level")
	check(not repository.delete_level("../draft").ok, "delete rejects path traversal")
	check(repository.delete_level(original.id).ok and repository.list_levels().entries.is_empty(), "confirmed repository delete isolates file in trash")
	check(not repository.export_level(path.path_join("invalid.json"), unfinished).ok, "invalid draft cannot export as playable")
	print("EDITOR_SAFETY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _write(path: String, data: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(data)
	file.close()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("EDITOR SAFETY FAIL: " + message)
