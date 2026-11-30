extends SceneTree
const Session = preload("res://scripts/game/game_session.gd")
const Background = preload("res://scripts/services/background_session_save.gd")
class CountingStore extends "res://scripts/services/campaign_store.gd":
	var replay_calls: int = 0
	func _replay(data: Dictionary, completed: bool) -> Dictionary:
		replay_calls += 1
		return super._replay(data, completed)
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("DEFERRED_RESUME FAIL: ", label)
func put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	check(file != null, "fixture file")
	if file != null: check(file.store_string(text), "fixture write"); file.close()
func finish(job: RefCounted) -> Dictionary:
	while not job.done: job.step(3, 0)
	return job.result
func _initialize() -> void:
	var directory: String = "user://deferred_resume_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var store := CountingStore.new(directory)
	check(store.load_all(false).ok and store.resume_presence() == {"exists":false,"index":-1,"status":"absent","error":""}, "missing")
	var session := Session.new()
	session.configure(store.entries[0].definition)
	for i: int in range(20):
		check(session.perform({"type":"move","direction":"U" if i % 2 == 0 else "D"}).accepted, "fixture command")
	check(store.save_session(0, session).ok, "save")
	var path: String = store._directory.path_join("resume.json")
	var original: String = FileAccess.get_file_as_string(path)
	var reader := CountingStore.new(directory)
	check(reader.load_all(false).ok, "deferred load")
	var presence: Dictionary = reader.resume_presence()
	check(presence.exists and presence.status == "unverified" and presence.index == 0 and presence.error.is_empty() and not presence.has("session"), "unverified metadata")
	presence.status = "valid"
	presence.exists = false
	check(reader.resume_presence().status == "unverified" and reader.resume_presence().exists and reader.replay_calls == 0, "isolated queries never replay")
	check(FileAccess.get_file_as_string(path) == original and not FileAccess.file_exists(path + ".bak"), "presence does not write")
	check(finish(reader.begin_restore()).ok and reader.replay_calls == 0 and reader.resume_presence().status == "unverified", "job validates without caching proof")
	check(reader.load_all().ok and reader.replay_calls == 1 and reader.resume_presence().status == "valid", "default load validates")
	var count: int = reader.replay_calls
	reader.entries[0].definition.title = "display only"
	check(reader.resume_presence().status == "valid" and reader.replay_calls == count, "title preserves gameplay proof")
	var entry: Dictionary = reader.entries[0]
	reader.entries[0] = reader.entries[1]
	reader.entries[1] = entry
	check(reader.resume_presence().index == 1 and reader.resume_presence().status == "unverified", "catalog reorder loses proof")
	reader.entries.remove_at(1)
	check(reader.resume_presence().exists and reader.resume_presence().index == -1 and reader.resume_presence().status == "invalid", "missing catalog entry")
	check(reader.load_all(false).ok, "reload")
	reader.entries[0].definition.maps[0].voxels[0].kind = "wall"
	check(reader.resume_presence().status == "invalid" and reader.resume_presence().exists, "gameplay hash")
	check(reader.load_all(false).ok, "restore definition")
	var bad: Dictionary = reader._resume.duplicate(true)
	bad.commands[1] = {"type":"wall_bomb","direction":"U"}
	put(path, JSON.stringify(bad))
	check(reader.load_all(false).ok and reader.resume_presence().status == "unverified", "structurally valid bad rule deferred")
	var rejected: Dictionary = finish(reader.begin_restore())
	check(not rejected.ok and rejected.command_index == 1 and rejected.error == "恢复命令无效或提前完成" and not rejected.has("session"), "actual restore rejects bad command")
	check(not reader.resume_summary().ok and reader.resume_presence().status == "invalid", "matching failed proof")
	reader._resume.move_count += 1
	check(reader.resume_presence().status == "unverified", "full document identity invalidates failed proof")
	reader._resume.commands = [42]
	check(reader.resume_presence().status == "invalid", "structural mutation")
	put(path, original)
	check(reader.load_all(false).ok, "before join")
	var background := Background.new(reader)
	check(session.perform({"type":"move","direction":"U"}).accepted and background.submit(0, session).ok, "submit background")
	count = reader.replay_calls
	check(reader.resume_presence().status == "unverified" and reader._resume.commands.size() == 21 and not background.is_busy() and reader.replay_calls == count, "presence joins existing background barrier")
	check(reader.clear_resume().ok and reader.resume_presence().status == "absent", "clear slot")
	check(reader.load_all(false).ok and not reader.resume_presence().exists, "empty marker prevents backup revival")
	# 坏文件回退、未来版本禁止覆盖、旧规则归档沿用原策略。
	put(path + ".bak", original)
	put(path, "broken")
	check(reader.load_all(false).ok and reader.resume_presence().status == "unverified" and "已读取备份" in reader.last_warning, "bad main uses backup")
	check(FileAccess.get_file_as_string(path) == "broken" and FileAccess.get_file_as_string(path + ".bak") == original, "load leaves bytes intact")
	put(path + ".bak", "broken backup")
	check(reader.load_all(false).ok and reader.resume_presence().exists and reader.resume_presence().status == "invalid", "both corrupt still protect start")
	check(DirAccess.remove_absolute(path) == OK, "remove fixture main")
	check(reader.load_all(false).ok and reader.resume_presence().exists and reader.resume_presence().status == "invalid", "missing main with corrupt backup protects start")
	put(path, '{"schema_version":99}')
	check(reader.load_all(false).ok and reader.resume_presence().status == "invalid" and not reader.clear_resume().ok and FileAccess.get_file_as_string(path) == '{"schema_version":99}', "future main protected")
	put(path, "broken")
	put(path + ".bak", '{"schema_version":99}')
	check(reader.load_all(false).ok and reader.resume_presence().exists and not reader.clear_resume().ok and FileAccess.get_file_as_string(path + ".bak") == '{"schema_version":99}', "future backup protected")
	put(path, '{"schema_version":2}')
	put(path + ".bak", original)
	check(reader.load_all(false).ok and reader.resume_presence().status == "invalid" and reader.clear_resume().ok, "legacy rejected then clear")
	check(FileAccess.get_file_as_string(reader._directory.path_join("resume-v2.json")) == '{"schema_version":2}', "legacy bytes preserved")
	print("DEFERRED_RESUME checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
