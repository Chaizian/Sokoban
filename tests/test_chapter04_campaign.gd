extends SceneTree
# C04-CAMPAIGN-REGRESSION / AC-103、104、106：只走公开服务和真实命令见证。
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
# 接入第四章前固定的九关逐文件SHA256；不依赖工程外快照。
const OLD_FILE_HASHES: Dictionary = {
  "c01_01.json": "9c8bfb4e98976e223d1af579e7eca18edd9f75b7b224391e999faecfc88d75c7",
  "c01_02.json": "6a46ab2736ef4dfe4fb2b66c92533c9fe87f0d523e37a0ddad487135d4746018",
  "c01_03.json": "fceb4440041f603cc88b97d8d10b1863457b1b8d5e7925097aafc5e225c267a7",
  "c02_01.json": "ebf512047be7e4fada5b728a0cfd3875acde9a1292e6e3fbafd1ec24dfcfd66c",
  "c02_02.json": "1a48dc46ae24dbfecde4b811e2ae011825f2ce6d5669e4edb77f3a138cb8b314",
  "c02_03.json": "27bf8e6284555cacab5cefc2147d66e2c92bdff566f46f95bfcfb053c48b826f",
  "c03_01.json": "d47bd930ede99c527caaa8f45fb824942bf2d2a40f35e4cc2b517a099a85638a",
  "c03_02.json": "cb390ac191a0d9dc1b5c13f750b14145b177239fe289929b274cb2312e48984d",
  "c03_03.json": "7ec39192341f7d2721e06e769d750945f16649f0372a5edea21e5856681a0b83"
}
var checks: int = 0
var failures: int = 0
var directory: String

func _initialize() -> void:
	directory = ProjectSettings.globalize_path("res://../.dev-logs/c04_campaign_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_run()
	print("C04_CAMPAIGN: %d checks, %d failures; fixtures: %s" % [checks, failures, directory])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("C04_CAMPAIGN FAIL: " + label)

func read_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func commands(index: int) -> Array:
	var id: String = "c%02d_%02d" % [index / 3 + 1, index % 3 + 1]
	if index < 3:
		var result: Array = []
		for direction: String in str(read_json("res://docs/chapter01/solver-report.json")[id].solution).to_upper():
			result.append({"type": "move", "direction": direction})
		return result
	if index < 9:
		return read_json("res://docs/chapter%02d/witnesses.json" % [index / 3 + 1])[id].commands
	return read_json("res://docs/chapter04/%s-witness.json" % id).commands

func session_for(store: RefCounted, index: int) -> RefCounted:
	var session := Session.new()
	session.configure(store.entries[index].definition)
	return session

func finish(store: RefCounted, index: int) -> RefCounted:
	var session: RefCounted = session_for(store, index)
	for command: Dictionary in commands(index):
		check(session.perform(command).accepted, "witness accepted %d %s" % [index, command])
	check(session.state.completed and not session.state.failed, "real witness completes %d" % index)
	check(store.record_complete(index, session).ok, "real completion persists %d" % index)
	return session

func _run() -> void:
	var store := Store.new(directory)
	check(store.load_all().ok, "production catalog loads")
	check(store.entries.size() == 17, "production catalog expected17 got%d" % store.entries.size())
	if store.entries.size() != 17: return
	for name: String in OLD_FILE_HASHES:
		check(FileAccess.get_sha256((("res://tests/fixtures/chapter" + name.substr(1,2) + "_revision1/") if not name.begins_with("c01_") else "res://data/levels/") + name) == OLD_FILE_HASHES[name], "old source bytes unchanged " + name)
	check(store.profile.completed.is_empty() and store.first_unfinished() == 0, "fresh profile")
	check(store.chapter_indices("c04") == [9, 10, 11], "fourth chapter ordered indices")
	check(store.chapter_indices("missing").is_empty(), "unknown chapter has no indices")
	for index: int in range(12):
		check(store.is_chapter_end(index) == (index % 3 == 2), "chapter end %d" % index)
		check(store.is_unlocked(index) == (index == 0), "fresh unlock %d" % index)
	check(not store.is_unlocked(-1) and not store.is_unlocked(17) and not store.is_chapter_end(17) and not store.is_chapter_end(-1), "boundary indices rejected")
	for offset: int in range(3):
		var entry: Dictionary = store.entries[9 + offset]
		check(entry.id == "c04_0%d" % (offset + 1) and entry.definition.revision == 3 and entry.chapter_title == "第四章 · 元素回廊", "fourth identity and revision")
		check(entry.requires == ["c03_03" if offset == 0 else "c04_0%d" % offset], "fourth prerequisite")
	_old_catalog_roundtrip(store)
	_free_select()
	for index: int in range(9, 12):
		check(store.first_unfinished() == index and store.is_unlocked(index), "next real unfinished %d" % index)
		if index < 11: check(not store.is_unlocked(index + 1), "next remains locked before completion")
		print("C04_CAMPAIGN restoring all prefixes level=", index)
		var session: RefCounted = _resume_every_prefix(store, index)
		var report: Dictionary = read_json("res://docs/chapter04/c04_0%d-witness.json" % (index - 8))
		check(session.state.action_count == report.actions and session.state.move_count == report.moves and session.state.push_count == report.pushes, "formal witness exact counters")
		session.used_hint = index == 10
		check(store.record_complete(index, session).ok and not store.has_resume(), "fourth completion clears resume")
		var record: Dictionary = store.profile.completed[index]
		check(record.level_id == store.entries[index].id and record.level_hash == store.content_hash(session.definition), "formal record identity")
		check(record.best_actions == report.actions and record.best_moves == report.moves and record.best_pushes == report.pushes, "best scores from witness")
		for key: String in Store.COUNTERS:
			check(record.latest_run[key] == session.state[key], "latest counter " + key)
		check(record.latest_run.used_hint == (index == 10) and not record.latest_run.completed_at.is_empty(), "hint and timestamp")
		check(store.load_all().ok and store.is_completed(index) and not store.best_label(index).is_empty(), "scores survive reload")
		check(session.undo() and not session.state.completed and store.is_completed(index), "undo completion preserves earned record")
		check(store.save_session(index, session).ok and store.restore_session().ok, "post-completion undo resumes")
		check(store.clear_resume().ok, "clear test resume")
	check(store.first_unfinished() == 12 and store.profile.completed.size() == 12, "all twelve complete no next index")
	check(store.is_chapter_end(11) and store.is_unlocked(12), "final chapter boundary")
	check(store.load_all().ok and store.first_unfinished() == 12 and not store.has_resume() and store.last_warning.is_empty(), "final restart clean")
	_preview_isolation(store)

func _old_catalog_roundtrip(store: RefCounted) -> void:
	# 真正用旧九关目录的Store写档，再让新目录读取；不手写profile或resume。
	var catalog: Dictionary = read_json("res://data/levels/catalog.json")
	catalog.chapters.resize(3)
	var path: String = directory.path_join("catalog-nine.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	check(file != null, "old catalog fixture writable")
	if file == null: return
	check(file.store_string(JSON.stringify(catalog)), "old catalog fixture written")
	file.close()
	var old := Store.new(directory, path)
	check(old.load_all().ok and old.entries.size() == 9, "explicit old nine catalog")
	for index: int in range(9):
		check(old.entries[index].id == store.entries[index].id and old.content_hash(old.entries[index].definition) == store.content_hash(store.entries[index].definition), "old identity content hash unchanged %d" % index)
		finish(old, index)
	check(old.first_unfinished() == -1 and old.profile.completed.size() == 9, "old catalog actually completed")
	for index: int in range(9):
		var partial: RefCounted = session_for(old, index)
		var initial: String = Rules.fingerprint(partial.state)
		check(partial.perform(commands(index)[0]).accepted and not partial.state.completed, "old unfinished witness prefix %d" % index)
		check(old.save_session(index, partial).ok and store.load_all().ok, "old directory writes/new directory loads %d" % index)
		var recovered: Dictionary = store.restore_session()
		check(recovered.ok and recovered.index == index, "old per-level resume identity %d" % index)
		if recovered.ok:
			check(Rules.fingerprint(recovered.session.state) == Rules.fingerprint(partial.state), "old per-level state preserved %d" % index)
			check(recovered.session.undo() and Rules.fingerprint(recovered.session.state) == initial, "old per-level undo preserved %d" % index)
	var saved: RefCounted = session_for(old, 7)
	check(saved.perform(commands(7)[0]).accepted and old.save_session(7, saved).ok, "old catalog real resume written")
	var profile_bytes: PackedByteArray = FileAccess.get_file_as_bytes(directory.path_join("profile.json"))
	var resume_bytes: PackedByteArray = FileAccess.get_file_as_bytes(directory.path_join("resume.json"))
	check(store.load_all().ok and store.last_warning.is_empty(), "new catalog accepts old files without migration warning")
	check(profile_bytes == FileAccess.get_file_as_bytes(directory.path_join("profile.json")) and resume_bytes == FileAccess.get_file_as_bytes(directory.path_join("resume.json")), "loading does not rewrite old files")
	check(Codec.canonical(store.profile) == Codec.canonical(old.profile) and store.profile.schema_version == 2, "all nine records preserved")
	for index: int in range(9): check(store.is_completed(index), "old completion current %d" % index)
	var restored: Dictionary = store.restore_session()
	check(restored.ok and restored.index == 7, "old resume identity restored")
	if restored.ok:
		check(Rules.fingerprint(restored.session.state) == Rules.fingerprint(saved.state), "old resume exact state")
		check(saved.undo() and restored.session.undo() and Rules.fingerprint(restored.session.state) == Rules.fingerprint(saved.state), "old undo history reconstructed")
	check(store.first_unfinished() == 9 and store.is_unlocked(9) and not store.is_unlocked(10), "old complete profile opens only fourth first")

func _resume_every_prefix(store: RefCounted, index: int) -> RefCounted:
	var session: RefCounted = session_for(store, index)
	var hashes: Array[String] = [Rules.fingerprint(session.state)]
	var witness: Array = commands(index)
	for step: int in range(witness.size()):
		check(session.perform(witness[step]).accepted and not session.state.failed, "formal command %d:%d" % [index, step])
		hashes.append(Rules.fingerprint(session.state))
		if step == witness.size() - 1: continue
		check(not session.state.completed and store.save_session(index, session).ok, "save every unfinished element/magnet prefix")
		var reader := Store.new(directory)
		check(reader.load_all().ok and reader.last_warning.is_empty(), "new Store loads prefix")
		var restored: Dictionary = reader.restore_session()
		check(restored.ok and restored.index == index, "prefix restores correct level")
		if not restored.ok: continue
		check(Rules.fingerprint(restored.session.state) == hashes[-1] and restored.session.state == session.state, "full state including element overrides and magnet resources")
		check(restored.session.commands == session.commands and restored.session.history.size() == step + 1, "restored command history exact")
		for previous: int in range(step, -1, -1):
			check(restored.session.undo() and Rules.fingerprint(restored.session.state) == hashes[previous], "restored full-state undo %d:%d:%d" % [index, step, previous])
	return session

func _free_select() -> void:
	var store := Store.new(directory.path_join("free"))
	check(store.load_all().ok and store.save_settings({"free_select": true}).ok, "enable free select on fresh profile")
	for index: int in range(12): check(store.is_unlocked(index) and not store.is_completed(index), "free select never completes %d" % index)
	check(not store.record_complete(11, session_for(store, 11)).ok, "unfinished free selection cannot record")
	check(store.load_all().ok and store.settings.free_select and store.profile.completed.is_empty(), "free select persists without records")
	check(store.save_settings({"free_select": false}).ok and not store.is_unlocked(9) and store.first_unfinished() == 0, "disable restores prerequisites")

func _preview_isolation(store: RefCounted) -> void:
	var before: Dictionary = store.profile.duplicate(true)
	for offset: int in range(3):
		var name: String = ["first", "second", "third"][offset]
		var loaded: Dictionary = Loader.load_file("res://data/demos/chapter04_%s_preview.json" % name)
		check(loaded.ok, "preview retained")
		if not loaded.ok: continue
		var session := Session.new()
		session.configure(loaded.definition)
		var preview_report: Dictionary = read_json("res://tests/fixtures/chapter04_revision1/c04_0%d-witness.json" % (offset + 1))
		for command: Dictionary in preview_report.commands: check(session.perform(command).accepted, "preview witness")
		check(session.state.completed and not store.record_complete(9 + offset, session).ok and not store.save_session(9 + offset, session).ok, "preview cannot become formal record or resume")
	check(store.profile == before, "preview rejected without profile mutation")
