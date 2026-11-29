extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("C02 FAIL: " + message)
func _initialize() -> void:
	var witnesses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter02/witnesses.json"))
	for id: String in witnesses:
		var loaded: Dictionary = Loader.load_file("res://data/levels/" + id + ".json")
		check(loaded.ok, id + " loads " + str(loaded.get("errors", [])))
		if not loaded.ok: continue
		var session := Session.new()
		session.configure(loaded.definition)
		check(witnesses[id].commands.size() >= 15 and witnesses[id].commands.size() <= 256, id + " bounded composed witness")
		var hashes: Array[String] = [Rules.fingerprint(session.state)]
		var commands: Array = witnesses[id].commands
		for i: int in range(commands.size()):
			var result: Dictionary = session.perform(commands[i])
			check(result.accepted and not session.state.failed, "%s step %d %s actor=%s boxes=%s reason=%s" % [id, i+1, commands[i], session.state.actors, session.state.boxes, result.get("reason")])
			if not result.accepted or session.state.failed: break
			hashes.append(Rules.fingerprint(session.state))
			if id == "c02_01" and i == 1:
				check(session.state.actors.actor_1.z == 2 and session.state.boxes.box_1 == Vector3i(5,2,0), "borrow tool without moving it")
			if id == "c02_02" and commands[i].type == "operate":
				check(session.state.rocks.rock_1 == Vector3i(5,3,0), "rock occupies northern route")
				check(session.state.cell_overrides.main[Vector3i(5,4,0)] == "air" and session.state.boxes.box_1 == Vector3i(4,5,0), "southern route opens after freight parking")
		print(id, " STATE ", session.state.actors, " ", session.state.boxes, " counts ", [session.state.move_count, session.state.push_count,session.state.action_count])
		check(session.state.completed, id + " complete")
		check(session.state.move_count == witnesses[id].moves and session.state.push_count == witnesses[id].pushes and session.state.action_count == witnesses[id].actions, id + " witness counters")
		var final_hash: String = Rules.fingerprint(session.state)
		for i: int in range(hashes.size()-2, -1, -1):
			check(session.undo() and Rules.fingerprint(session.state) == hashes[i], id + " full hash undo " + str(i))
		check(session.commands.is_empty() and session.history.is_empty() and not session.undo(), id + " history exhausted")
		if hashes.size() == commands.size()+1:
			for command: Dictionary in commands:
				check(session.perform(command).accepted and not session.state.failed, id + " repeat command")
			check(Rules.fingerprint(session.state) == final_hash and session.state.completed, id + " repeat hash")
		if id == "c02_03":
			session.restart()
			for direction: String in "DDDLLL":
				check(session.perform({"type":"move", "direction":direction}).accepted and not session.state.failed, "approach shield safely")
			var safe_hash: String = Rules.fingerprint(session.state)
			var exposed: Dictionary = session.perform({"type":"move", "direction":"U"})
			check(not exposed.accepted and not session.state.failed and Rules.fingerprint(session.state) == safe_hash, "unsafe exposure rejected atomically")
			check(Rules.fingerprint(session.state) == safe_hash, "rejected exposure preserves safe state")
	print("CHAPTER02: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
