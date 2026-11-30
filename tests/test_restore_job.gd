extends SceneTree
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Background = preload("res://scripts/services/background_session_save.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("RESTORE_JOB FAIL: ", label)
func finish(job: RefCounted) -> Dictionary:
	while not job.done: job.step(7, 0)
	return job.result
func _initialize() -> void:
	var store := Store.new("user://restore_job_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	check(store.load_all().ok, "load")
	var session := Session.new()
	session.configure(store.entries[0].definition)
	var initial: String = Rules.fingerprint(session.state)
	for i: int in range(1000):
		if not session.perform({"type":"move", "direction":"U" if i % 2 == 0 else "D"}).accepted:
			check(false, "fixture"); quit(1); return
	session.used_hint = true
	check(store.save_session(0, session).ok, "save")
	var valid: Dictionary = store._resume.duplicate(true)
	var path: String = store._directory.path_join("resume.json")
	var disk: String = FileAccess.get_file_as_string(path)
	var job: RefCounted = store.begin_restore()
	check(not job.done and job.processed == 0 and job.total == 1000, "ready")
	job.step(3, 0)
	check(job.processed == 3 and not job.done, "command cap without time budget")
	job.step(0, 1)
	check(job.processed == 4, "at least one transaction")
	var framed: Dictionary = finish(job)
	var sync: Dictionary = store.restore_session()
	check(framed.ok and sync.ok and framed.index == sync.index, "sync/framed success")
	check(Rules.fingerprint(framed.session.state) == Rules.fingerprint(sync.session.state) and framed.session.commands == sync.session.commands and framed.session.used_hint, "exact state/history/hint")
	for i: int in range(1000):
		if not framed.session.undo(): check(false, "undo"); break
	check(Rules.fingerprint(framed.session.state) == initial and framed.session.history.is_empty(), "complete undo")
	job = store.begin_restore()
	job.step(10, 0)
	job.cancel()
	job.step()
	check(job.done and not job.result.ok and not job.result.has("session"), "cancel middle")
	job = store.begin_restore()
	job.cancel()
	check(job.done and not job.result.ok, "cancel before first")
	job = store.begin_restore()
	finish(job)
	job.cancel()
	check(not job.result.ok and not job.result.has("session"), "cancel completed before adoption")
	check(FileAccess.get_file_as_string(path) == disk and store._resume == valid and not FileAccess.file_exists(path + ".bak"), "cancel does not write or change source")
	for field: String in ["commands", "final_state_hash", "move_count", "used_hint"]:
		store._resume = valid.duplicate(true)
		job = store.begin_restore()
		if field == "commands": store._resume.commands[0] = {"type":"move", "direction":"bad"}
		elif field == "final_state_hash": store._resume[field] = "0".repeat(64)
		elif field == "used_hint": store._resume[field] = false
		else: store._resume[field] += 1
		check(not store.is_restore_current(job), "full identity " + field)
		check(finish(job).ok, "independent snapshot " + field)
		var bad: RefCounted = store.begin_restore()
		var a: Dictionary = finish(bad)
		var b: Dictionary = store.restore_session()
		check(a.ok == b.ok and a.error == b.error, "failure parity " + field)
		if field != "used_hint": check(not a.ok and not a.has("session"), "reject " + field)
	store._resume = valid.duplicate(true)
	job = store.begin_restore()
	var original: Dictionary = store.entries[0].definition.duplicate(true)
	store.entries[0].definition.maps[0].voxels[0].kind = "wall"
	check(not store.is_restore_current(job) and finish(job).ok, "definition snapshot")
	store.entries[0].definition = original
	job = store.begin_restore()
	var entry: Dictionary = store.entries[0]
	store.entries[0] = store.entries[1]
	store.entries[1] = entry
	check(not store.is_restore_current(job), "catalog index")
	store.entries[1] = store.entries[0]
	store.entries[0] = entry
	check(store.is_restore_current(job), "identity restored")
	var background := Background.new(store)
	check(session.perform({"type":"move", "direction":"U"}).accepted and background.submit(0, session).ok, "background submit")
	job = store.begin_restore()
	check(job.total == 1001 and finish(job).ok and store.is_restore_current(job), "barrier before snapshot")
	# 协议合法但规则拒绝的命令，必须保留原失败文案与定位。
	store._resume = valid.duplicate(true)
	store._resume.commands[1] = {"type":"wall_bomb", "direction":"U"}
	job = store.begin_restore()
	var rejected: Dictionary = finish(job)
	check(not rejected.ok and rejected.error == "恢复命令无效或提前完成" and rejected.command_index == 1, "rule rejection context")
	for counter: String in Store.COUNTERS:
		store._resume = valid.duplicate(true)
		store._resume[counter] += 1
		check(finish(store.begin_restore()).error == "恢复计数不一致", "counter " + counter)
	store._resume = valid.duplicate(true)
	store._resume.commands = [42]
	check(store.begin_restore().done and store.restore_session().error == "没有有效恢复槽", "non dictionary command")
	store._resume = valid.duplicate(true)
	store._resume.commands.resize(10001)
	check(store.begin_restore().done and not store.restore_session().ok, "command limit")
	store._resume = valid.duplicate(true)
	store._resume.level_id = "x".repeat(Store.MAX_BYTES)
	check(store.begin_restore().done and not store.restore_session().ok, "byte limit")
	store._resume = valid.duplicate(true)
	job = store.begin_restore()
	var other := Store.new()
	other.entries = store.entries.duplicate(true)
	other._resume = valid.duplicate(true)
	check(not other.is_restore_current(job), "store ownership")
	# 上限历史分帧恢复，逐步核对撤销到初始态，不能仅重建末态。
	session.restart()
	for i: int in range(10000):
		if not session.perform({"type":"move", "direction":"U" if i % 2 == 0 else "D"}).accepted:
			check(false, "10000 fixture"); quit(1); return
	store._resume = store._session_data(0, session)
	job = store.begin_restore()
	var long_result: Dictionary = finish(job)
	check(long_result.ok and long_result.session.history.size() == 10000, "10000 history")
	var undo_ok: bool = true
	for i: int in range(10000):
		undo_ok = undo_ok and session.undo() and long_result.session.undo()
		if Rules.fingerprint(session.state) != Rules.fingerprint(long_result.session.state): undo_ok = false; break
	check(undo_ok and long_result.session.history.is_empty() and Rules.fingerprint(long_result.session.state) == initial, "10000 full undo hashes")
	store._resume = {}
	job = store.begin_restore()
	check(job.done and not job.result.ok, "invalid slot immediate")
	print("RESTORE_JOB checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
