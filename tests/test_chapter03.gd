extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var reports: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter03/witnesses.json"))
	for id: String in reports:
		var loaded: Dictionary = Loader.load_file("res://data/levels/" + id + ".json")
		check(loaded.ok, id + " valid " + str(loaded.get("errors", [])))
		if not loaded.ok: continue
		var session := Session.new()
		session.configure(loaded.definition)
		var hashes: Array[String] = [Rules.fingerprint(session.state)]
		var banks: Array[Dictionary] = [session.state.duplicate(true)]
		for index: int in range(reports[id].commands.size()):
			var command: Dictionary = reports[id].commands[index]
			var result: Dictionary = session.perform(command)
			check(result.accepted and not session.state.failed, "%s command %d %s reason=%s actor=%s boxes=%s" % [id, index, command, result.reason, session.state.actors, session.state.boxes])
			if not result.accepted or session.state.failed: break
			hashes.append(Rules.fingerprint(session.state))
			if id == "c03_02" and index in [6, 13, 22]: banks.append(session.state.duplicate(true))
		check(session.state.completed, id + " completes")
		check(session.state.action_count == reports[id].actions and session.state.move_count == reports[id].moves and session.state.push_count == reports[id].pushes, id + " witness counters")
		print(id, " COUNTS ", [session.state.action_count, session.state.move_count, session.state.push_count])
		var final_hash: String = Rules.fingerprint(session.state)
		for index: int in range(hashes.size() - 2, -1, -1):
			check(session.undo() and Rules.fingerprint(session.state) == hashes[index], id + " exact undo " + str(index))
		check(session.commands.is_empty() and session.history.is_empty(), id + " empty history after undo")
		if hashes.size() == reports[id].commands.size() + 1:
			for command: Dictionary in reports[id].commands: check(session.perform(command).accepted, id + " repeat witness")
			check(session.state.completed and Rules.fingerprint(session.state) == final_hash, id + " deterministic repeat")
		if id == "c03_02" and not OS.get_cmdline_user_args().has("--skip-fuzz"): _fuzz(loaded.definition, banks)
	print("CHAPTER03: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _fuzz(definition: Dictionary, banks: Array[Dictionary]) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 0xC03B
	var kinds: Array[String] = ["move", "climb", "spring", "glue"]
	var directions: Array[String] = ["U", "D", "L", "R"]
	var valid: int = 0
	for iteration: int in range(1000):
		var session := Session.new()
		session.configure(definition)
		session.state = banks[random.randi_range(0, banks.size() - 1)].duplicate(true)
		var before: String = Rules.fingerprint(session.state)
		var choices: Array[Dictionary] = []
		for kind: String in kinds:
			for direction: String in directions:
				var command: Dictionary = {"type": kind, "direction": direction}
				if Rules.apply_command(definition, session.state, command).accepted: choices.append(command)
		if choices.is_empty(): continue
		var selected: Dictionary = choices[random.randi_range(0, choices.size() - 1)]
		check(session.perform(selected).accepted and session.undo() and Rules.fingerprint(session.state) == before, "seed C03B full-state move/undo %d %s" % [iteration, selected])
		valid += 1
	check(valid == 1000, "1000 valid moves/undo across prebond bonded launched and released states")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAPTER03 FAIL: " + message)
