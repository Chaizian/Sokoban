extends SceneTree
const Repository = preload("res://scripts/editor/editor_repository.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var path: String = ProjectSettings.globalize_path("res://../.dev-logs/custom_scores_%d" % Time.get_ticks_usec())
	var repository := Repository.new(path)
	var data: Dictionary = Loader.load_file("res://data/levels/c1_01.json").definition
	var session := Session.new()
	session.configure(data)
	check(not repository.record_completion(session).ok, "unfinished custom session cannot record score")
	for direction: String in "UR": session.perform({"type": "move", "direction": direction})
	check(session.state.completed and repository.record_completion(session).ok, "verified custom completion records")
	var label: String = repository.best_label(data)
	check(not label.is_empty(), "current content exposes best label")
	var reopened := Repository.new(path)
	check(reopened.best_label(data) == label, "best score is file-backed")
	session.restart()
	for direction: String in "UDUR":
		check(session.perform({"type": "move", "direction": direction}).accepted, "longer winning witness is accepted")
	check(reopened.record_completion(session).ok and reopened.best_label(data) == label, "slower completion never replaces better score")
	var changed: Dictionary = data.duplicate(true)
	changed.boxes[0].position = [1, 1, 0]
	check(reopened.best_label(changed).is_empty(), "layout change never borrows old score")
	var other: Dictionary = data.duplicate(true)
	other.id = "another_custom_level"
	check(reopened.best_label(other).is_empty(), "identical layout with different ID remains independent")
	var score_directory: String = path.path_join("scores")
	var files: PackedStringArray = DirAccess.get_files_at(score_directory)
	var file_path: String = score_directory.path_join(files[0])
	var previous: String = FileAccess.get_file_as_string(file_path)
	session.state.action_count += 1
	check(not reopened.record_completion(session).ok and FileAccess.get_file_as_string(file_path) == previous, "tampered counters fail replay and preserve score")
	session.state.action_count -= 1
	var future: Dictionary = JSON.parse_string(previous)
	future.schema_version = 2
	var future_text: String = JSON.stringify(future)
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(future_text)
	file.close()
	check(not reopened.record_completion(session).ok and FileAccess.get_file_as_string(file_path) == future_text, "future independent score schema is never overwritten")
	print("CUSTOM_SCORES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CUSTOM SCORE FAIL: " + message)
