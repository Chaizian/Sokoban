extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var loaded: Dictionary = Loader.load_file("res://data/demos/chapter04_first_preview.json")
	check(loaded.ok, "strict loader " + str(loaded.get("errors", [])))
	if not loaded.ok:
		quit(1)
		return
	var witness: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/chapter04_revision1/c04_01-witness.json"))
	var session := Session.new()
	session.configure(loaded.definition)
	var hashes: Array[String] = [Rules.fingerprint(session.state)]
	var cooled: int = 0
	var melted: int = 0
	for index: int in range(witness.commands.size()):
		var command: Dictionary = witness.commands[index]
		var result: Dictionary = session.perform(command)
		check(result.accepted and not session.state.failed, "step %d %s reason=%s actor=%s boxes=%s" % [index + 1, command, result.reason, session.state.actors, session.state.boxes])
		if not result.accepted or session.state.failed: break
		for event: Dictionary in result.events:
			if event.type == "voxel_cooled": cooled += 1
			if event.type == "voxel_melted": melted += 1
		hashes.append(Rules.fingerprint(session.state))
		print("STEP ", index + 1, " ", session.state.actors, " ", session.state.boxes)
	check(session.state.completed, "complete")
	print("COUNTS ", [session.state.action_count, session.state.move_count, session.state.push_count], " REACTIONS ", [cooled, melted])
	check(session.state.action_count == witness.actions and session.state.move_count == witness.moves and session.state.push_count == witness.pushes, "witness counters")
	check(cooled == 1 and melted == 1, "one water and one fire reaction")
	var final_hash: String = Rules.fingerprint(session.state)
	for index: int in range(hashes.size() - 2, -1, -1):
		check(session.undo() and Rules.fingerprint(session.state) == hashes[index], "full state undo " + str(index))
	check(session.history.is_empty() and session.commands.is_empty(), "history cleared")
	if hashes.size() == witness.commands.size() + 1:
		for command: Dictionary in witness.commands: check(session.perform(command).accepted, "repeat command")
		check(session.state.completed and Rules.fingerprint(session.state) == final_hash, "deterministic replay")
	# 定向禁用源并重放同一运输方案，不代表穷举所有解。
	for source: String in ["water", "fire"]:
		var variant: Dictionary = loaded.definition.duplicate(true)
		for box: Dictionary in variant.boxes:
			if box.id == source: box.erase("element")
		check(Loader.validate(variant).ok, source + " variant legal")
		var probe := Session.new()
		probe.configure(variant)
		var stopped: int = 0
		for index: int in range(witness.commands.size()):
			var before: String = Rules.fingerprint(probe.state)
			var result: Dictionary = probe.perform(witness.commands[index])
			if not result.accepted:
				check(Rules.fingerprint(probe.state) == before, source + " reject atomic")
				stopped = index + 1
				break
			if probe.state.failed:
				check(probe.undo() and Rules.fingerprint(probe.state) == before, source + " hazard undo")
				stopped = index + 1
				break
		check(stopped > 0 and not probe.state.completed, source + " targeted skip fails")
		if source == "water": check(probe.state.cell_overrides.main.is_empty(), "bridge not cooled")
		if source == "fire": check(probe.state.boxes.cargo == Vector3i(5, 3, 1), "cargo not lowered")
		print("BYPASS ", source, " stopped at ", stopped)
	print("CHAPTER04_FIRST: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAPTER04_FIRST FAIL: " + label)
