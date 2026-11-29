extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("C04_NEW FAIL: ", label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	for id: String in ["c04_01", "c04_02", "c04_03"]:
		_verify(id)
	print("CHAPTER04_NEW_CONTROLS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _verify(id: String) -> void:
	var loaded: Dictionary = Loader.load_file("res://data/levels/" + id + ".json")
	check(loaded.ok, id + " strict loader " + str(loaded.errors))
	if not loaded.ok: return
	var d: Dictionary = loaded.definition
	check(d.revision == 3, id + " revision2")
	check(d.required_features.slice(-2) == ["contextual_climbing", "automatic_mechanisms"], id + " ordered capabilities")
	check(d.get("ladders") == [], id + " no ladders needed")
	check(d.has("stations"), id + " explicit stations")
	if not d.required_features.has("automatic_mechanisms"): return
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter04/" + id + "-witness.json"))
	var s := Session.new()
	s.configure(d)
	var hashes: Array[String] = [Rules.fingerprint(s.state)]
	var magnetic_moves: int = 0
	if id == "c04_02": check(not d.features.any(func(f: Dictionary) -> bool: return f.kind == "spring") and d.features[0].mode == "attract" and d.features[0].range == 4, "continuous magnet distinct from spring")
	var climb_count: int = 0
	var operation_count: int = 0
	for index: int in range(w.commands.size()):
		var command: Dictionary = w.commands[index]
		check(command.type in ["move", "operate"], id + " public input only")
		# 每个见证前态拒绝旧输入，拒绝不能改状态、计数或历史。
		for bypass: Dictionary in [{"type":"climb","direction":"D"}, {"type":"magnet","direction":"D"}, {"type":"spring","direction":"D"}, {"type":"glue","direction":"D"}, {"type":"wall_bomb","direction":"D"}, {"type":"power_push"}]:
			var count: int = s.history.size()
			check(not s.perform(bypass).accepted and Rules.fingerprint(s.state) == hashes.back() and s.history.size() == count, id + " bypass atomic " + str(index))
		check(command.type == "move", id + " no active mechanism command")
		var result: Dictionary = s.perform(command)
		check(result.accepted and not s.state.failed, id + " step %d %s reason=%s" % [index+1, command, result.reason])
		if not result.accepted or s.state.failed: return
		for event: Dictionary in result.events:
			if event.type == "player_climbed": climb_count += 1
			if event.type == "box_moved" and event.get("id") in ["cargo","cargo_b"]: magnetic_moves += 1
		hashes.append(Rules.fingerprint(s.state))
	check(s.state.completed, id + " final completed")
	check(s.state.action_count == w.actions and s.state.move_count == w.moves and s.state.push_count == w.pushes, id + " exact counters")
	check(climb_count > 0 if id == "c04_02" else climb_count == (1 if id == "c04_01" else 0), id + " terrain auto climbing")
	check(operation_count == 0 and d.stations.is_empty(), id + " no mechanism switches")
	check(s.commands == w.commands, id + " public history preserved")
	if id == "c04_02": check(magnetic_moves >= 2,"both metal cargo attracted automatically")
	var final_hash: String = hashes.back()
	for index: int in range(hashes.size()-2,-1,-1):
		check(s.undo() and Rules.fingerprint(s.state) == hashes[index], id + " full undo " + str(index))
	check(s.history.is_empty() and s.commands.is_empty(), id + " history cleared")
	for command: Dictionary in w.commands:
		check(s.perform(command).accepted, id + " deterministic replay step")
	check(s.state.completed and Rules.fingerprint(s.state) == final_hash, id + " replay final fingerprint")
	print("C04_NEW REPORT ", id, " counts=", [s.state.action_count,s.state.move_count,s.state.push_count], " climbs=", climb_count, " operates=", operation_count, " final=", final_hash)
