extends SceneTree
const Store = preload("res://scripts/services/campaign_store.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
var failures: int = 0
var chapter_number: int = 2
func check(ok: bool, label: String) -> void:
	if not ok: failures += 1; printerr("FAIL: ",label)
func _initialize() -> void:
	var directory: String = "user://chapter_migration_%d_%d" % [chapter_number, OS.get_process_id()]
	var base_index: int = (chapter_number - 1) * 3
	var fixture: String = "res://tests/fixtures/chapter%02d_revision1/" % chapter_number
	var old := Store.new(directory)
	check(old.load_all().ok,"catalog")
	for i: int in range(3):
		old.entries[i+base_index].definition = Loader.load_file(fixture + "c%02d_0%d.json" % [chapter_number, i+1]).definition
	var first := Session.new()
	first.configure(old.entries[0].definition)
	var first_report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	for direction: String in str(first_report.c01_01.solution).to_upper(): first.perform({"type":"move","direction":direction})
	check(old.record_complete(0,first).ok,"unchanged chapter one record")
	var witnesses: Dictionary = {}
	if chapter_number < 4:
		witnesses = JSON.parse_string(FileAccess.get_file_as_string(fixture + "witnesses.json"))
	else:
		for i: int in range(1,4): witnesses["c04_0%d" % i] = JSON.parse_string(FileAccess.get_file_as_string(fixture + "c04_0%d-witness.json" % i))
	var completed := Session.new()
	completed.configure(old.entries[base_index].definition)
	for command: Dictionary in witnesses["c%02d_01" % chapter_number].commands: check(completed.perform(command).accepted,"old witness")
	check(old.record_complete(base_index,completed).ok,"real old completion")
	var partial := Session.new()
	partial.configure(old.entries[base_index+1].definition)
	check(partial.perform(witnesses["c%02d_02" % chapter_number].commands[0]).accepted and old.save_session(base_index+1,partial).ok,"real old resume")
	var profile_path: String = ProjectSettings.globalize_path(directory).path_join("profile.json")
	var resume_path: String = ProjectSettings.globalize_path(directory).path_join("resume.json")
	var profile_hash: String = FileAccess.get_sha256(profile_path)
	var resume_hash: String = FileAccess.get_sha256(resume_path)
	var current := Store.new(directory)
	check(current.load_all().ok,"new catalog loads old storage")
	check(current.entries[base_index].definition.revision == 3,"new content active")
	check(current.is_completed(0),"unchanged record preserved")
	check(not current.is_completed(base_index) and current.best_label(base_index).is_empty(),"old score not applied to new layout")
	check(not current.has_resume() and not current.restore_session().ok,"old scene not replayed onto new definition")
	check(not current.last_warning.contains("旧版记录已保留"),"score compatibility details stay out of player warnings")
	check(FileAccess.get_sha256(profile_path)==profile_hash and FileAccess.get_sha256(resume_path)==resume_hash,"loading leaves both old files intact")
	print("CHAPTER_MIGRATION chapter=", chapter_number, " failures=",failures)
	quit(1 if failures else 0)
