extends SceneTree

const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	for test_name: String in ["test_runner", "test_validation", "test_moves", "test_goal_departure", "test_history", "test_random_undo", "test_replay", "test_catalog_witnesses"]:
		if call(test_name) != true:
			failed += 1
			printerr("FAIL: test did not finish: ", test_name)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func check(value: bool, label: String) -> void:
	if value:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)

func fixture() -> Dictionary:
	return Loader.load_file("res://data/levels/c1_01.json")

func test_runner() -> bool:
	check(not OS.get_cmdline_user_args().has("--force-failure"), "runner reports deliberate failure")
	return true

func test_validation() -> bool:
	var loaded: Dictionary = fixture()
	check(loaded.ok, "valid schema2 fixture loads")
	if not loaded.ok:
		return false
	var base: Dictionary = loaded.definition
	for mutation: String in ["version", "fraction", "overlap", "duplicate", "feature", "hidden_feature", "terrain", "goal_count", "unknown", "root"]:
		var data: Dictionary = base.duplicate(true)
		match mutation:
			"version": data.schema_version = 9
			"fraction": data.actors[0].position = [1.5, 2]
			"overlap": data.actors[0].position = data.boxes[0].position
			"duplicate": data.boxes[0].id = data.actors[0].id
			"feature": data.required_features = ["handle_pull"]
			"hidden_feature": data.boxes[0].weight = 2
			"terrain": data.maps[0].voxels[0].position = [-1, 0, -1]
			"goal_count": data.goals = []
			"unknown": data.surprise = true
			"root": data.root_map_id = "missing"
		check(not Loader.validate(data).ok, "reject " + mutation)
	check(not Loader.load_file("res://missing.json").ok, "missing file handled")
	check(not Loader.parse_text("{broken").ok, "invalid JSON handled")
	check(not Loader.parse_text("[]").ok, "non-object handled")
	return true

func test_moves() -> bool:
	var definition: Dictionary = fixture().definition
	var state: Dictionary = Rules.build_initial_state(definition)
	var before: String = Rules.fingerprint(state)
	var invalid: Dictionary = Rules.apply_command(definition, state, {"type": "pull", "direction": "R"})
	check(not invalid.accepted and Rules.fingerprint(state) == before, "unsupported command leaves input untouched")
	check(not Rules.apply_command(definition, state, {"type": "move", "direction": "NE"}).accepted, "diagonal rejected")
	var walk: Dictionary = Rules.apply_command(definition, state, {"type": "move", "direction": "U"})
	check(walk.accepted and walk.state.actors.actor_1 == Vector3i(2, 2, 0), "walk")
	check(walk.state.move_count == 1 and walk.state.push_count == 0, "walk counters")
	check(Rules.fingerprint(state) == before, "pure rule does not mutate input")
	var push: Dictionary = Rules.apply_command(definition, walk.state, {"type": "move", "direction": "R"})
	check(push.accepted and push.completed and push.state.boxes.box_1 == Vector3i(4, 2, 0), "push onto goal wins")
	check(push.state.action_count == 2 and push.state.push_count == 1, "push counters")
	check(not Rules.apply_command(definition, push.state, {"type": "move", "direction": "L"}).accepted, "completed session does not keep moving")
	var at_wall: Dictionary = state.duplicate(true)
	at_wall.actors.actor_1 = Vector3i(1, 1, 0)
	var blocked: Dictionary = Rules.apply_command(definition, at_wall, {"type": "move", "direction": "L"})
	check(not blocked.accepted and blocked.state == at_wall, "wall blocks without changing counters")
	at_wall.actors.actor_1 = Vector3i(0, 1, 0)
	check(not Rules.apply_command(definition, at_wall, {"type": "move", "direction": "L"}).accepted, "out-of-map destination blocked")
	var second: Dictionary = walk.state.duplicate(true)
	second.boxes.extra = Vector3i(4, 2, 0)
	check(not Rules.apply_command(definition, second, {"type": "move", "direction": "R"}).accepted, "box chain blocked")
	return true

func test_history() -> bool:
	var session = Session.new()
	session.configure(fixture().definition)
	var initial: String = Rules.fingerprint(session.state)
	check(not session.undo(), "empty undo safe")
	session.perform({"type": "move", "direction": "U"})
	session.perform({"type": "move", "direction": "R"})
	check(session.state.completed, "session completed")
	check(session.undo() and not session.state.completed, "undo victory")
	check(session.state.action_count == 1 and session.state.push_count == 0, "undo counters")
	session.perform({"type": "move", "direction": "R"})
	check(session.rewind_key_action() and session.state.action_count == 1, "rewind last push")
	session.restart()
	check(Rules.fingerprint(session.state) == initial and session.commands.is_empty(), "restart exact")
	var count_before: int = session.history.size()
	check(not session.perform({"type": "move", "direction": "bad"}).accepted and session.history.size() == count_before, "invalid command has no history")
	var layout_before: String = JSON.stringify(session.definition)
	session.perform({"type": "move", "direction": "D"})
	check(JSON.stringify(session.definition) == layout_before, "gameplay cannot mutate initial layout")
	check(not session.rewind_key_action(), "no push means no key action to rewind")
	return true

func test_goal_departure() -> bool:
	var definition: Dictionary = fixture().definition.duplicate(true)
	definition.boxes.append({"id": "box_2", "map_id": "main", "position": [1, 4, 0], "tag": "neutral", "weight": 1, "handles": []})
	definition.goals.append({"id": "goal_2", "map_id": "main", "position": [5, 4, 0], "accept_tag": "neutral"})
	var state: Dictionary = Rules.build_initial_state(definition)
	state.actors.actor_1 = Vector3i(3, 2, 0)
	state.boxes.box_1 = Vector3i(4, 2, 0)
	var result: Dictionary = Rules.apply_command(definition, state, {"type": "move", "direction": "R"})
	check(result.accepted and not result.completed and result.state.boxes.box_1 == Vector3i(5, 2, 0), "box can leave goal while level unfinished")
	return true

func test_random_undo() -> bool:
	var session = Session.new()
	session.configure(fixture().definition)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261125
	var directions: Array[String] = ["U", "D", "L", "R"]
	for index: int in range(1000):
		var before: String = Rules.fingerprint(session.state)
		var result: Dictionary = session.perform({"type": "move", "direction": directions[rng.randi_range(0, 3)]})
		if result.accepted:
			check(session.undo() and Rules.fingerprint(session.state) == before, "seeded undo %d" % index)
			# 再次推进，使随机路径遍历多个状态，而非总在起点试一步。
			session.perform({"type": "move", "direction": directions[(index + 1) % directions.size()]})
			if session.state.completed or index % 31 == 0:
				session.restart()
		else:
			check(Rules.fingerprint(session.state) == before, "seeded invalid %d" % index)
	return true

func test_replay() -> bool:
	var loaded: Dictionary = fixture()
	var session = Session.new()
	session.configure(loaded.definition)
	for direction: String in ["U", "R"]:
		check(session.perform({"type": "move", "direction": direction}).accepted, "witness " + direction)
	check(session.state.completed and session.state.move_count == 2 and session.state.push_count == 1, "c1_01 witness UR")
	print("LEVEL c1_01: runtime replay UR, 2 moves, 1 push; not a difficulty/playtest claim")
	return true

func test_catalog_witnesses() -> bool:
	var solutions: Dictionary = {"c1_01": "UR", "c1_02": "URURD", "c1_03": "ULLDRR"}
	for id: String in solutions:
		var loaded: Dictionary = Loader.load_file("res://data/levels/" + id + ".json")
		check(loaded.ok, id + " structure")
		if not loaded.ok:
			continue
		var session = Session.new()
		session.configure(loaded.definition)
		var witness: String = solutions[id]
		for direction: String in witness:
			check(session.perform({"type": "move", "direction": direction}).accepted, id + " witness move")
		check(session.state.completed, id + " final victory")
		print("LEVEL %s: runtime replay %s, %d moves, %d pushes" % [id, witness, session.state.move_count, session.state.push_count])
	return true
