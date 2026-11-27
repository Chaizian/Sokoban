extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Space = preload("res://scripts/core/cell_space.gd")
const Spring = preload("res://scripts/core/spring_rules.gd")
const COMMAND: Dictionary = {"type": "spring", "direction": "R"}
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "height + spring fixture valid")
	var state: Dictionary = Rules.build_initial_state(data)
	var before: String = Rules.fingerprint(state)
	var prepared: Dictionary = Spring.prepare(data, state, COMMAND)
	check(prepared.accepted and prepared.state.boxes.box_1 == Vector3i(5, 2, 0), "prepare launches full range")
	check(Rules.fingerprint(state) == before, "prepare leaves input unchanged")
	var expected: Dictionary = state.duplicate(true)
	expected.boxes.box_1 = Vector3i(5, 2, 0)
	check(Rules.fingerprint(prepared.state) == Rules.fingerprint(expected), "prepare only changes cargo")
	if prepared.accepted:
		check(prepared.events == [{"type": "box_launched", "id": "box_1", "map_id": "main", "from": Vector3i(3, 2, 0), "to": Vector3i(5, 2, 0), "path": [Vector3i(4, 2, 0), Vector3i(5, 2, 0)]}], "event contains ordered traversed cells")
	var result: Dictionary = Rules.apply_command(data, state, COMMAND)
	check(result.accepted and result.state.boxes.box_1 == Vector3i(5, 2, 0), "public launch")
	check(result.state.action_count == 1 and result.state.move_count == 0 and result.state.push_count == 0, "public action counts once")
	for heading: String in ["U", "D", "L", "R"]:
		var directed: Dictionary = fixture()
		var offset: Vector3i = Space.DIRECTIONS[heading]
		var cargo: Vector3i = Vector3i(2, 2, 0) + offset
		directed.features[0].direction = heading
		directed.features[0].range = 1
		directed.boxes[0].position = [cargo.x, cargo.y, cargo.z]
		# 玩家从下方触发，发射由机关自身方向决定。
		var trigger: String = "U" if heading != "D" else "D"
		directed.actors[0].position = [2, 3, 0] if trigger == "U" else [2, 1, 0]
		directed.maps[0].voxels.back().kind = "stone"
		state = Rules.build_initial_state(directed)
		result = Rules.apply_command(directed, state, {"type": "spring", "direction": trigger})
		check(result.accepted and result.state.boxes.box_1 == cargo + offset, "stone spring direction " + heading)
	for field: String in ["range", "capacity"]:
		for invalid: int in [0, 13]:
			var bounded: Dictionary = fixture()
			bounded.features[0][field] = invalid
			reject_unchanged(bounded, field + " outside 1..12")
	var session := Session.new()
	session.configure(data)
	check(session.perform(COMMAND).accepted and session.undo() and Rules.fingerprint(session.state) == before, "undo restores full fingerprint")
	check(session.perform(COMMAND).accepted, "launch again before restart")
	session.restart()
	check(Rules.fingerprint(session.state) == before and session.history.is_empty() and session.commands.is_empty(), "restart restores initial state and history")
	var gap: Dictionary = fixture()
	gap.maps[0].voxels = gap.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [4, 2, -1])
	result = Rules.apply_command(gap, Rules.build_initial_state(gap), COMMAND)
	check(result.accepted and not result.state.failed and result.state.boxes.box_1 == Vector3i(5, 2, 0), "cross gap without intermediate gravity")
	gap.maps[0].voxels = gap.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [5, 2, -1])
	state = Rules.build_initial_state(gap)
	prepared = Spring.prepare(gap, state, COMMAND)
	check(prepared.accepted and prepared.state.boxes.box_1.z == 0 and not prepared.state.failed, "prepare does not settle final gap")
	result = Rules.apply_command(gap, state, COMMAND)
	check(result.accepted and result.state.failed, "public final landing settles")
	for kind: String in ["wall", "stone", "breakable"]:
		var blocked: Dictionary = fixture()
		blocked.maps[0].voxels.append({"position": [4, 2, 0], "kind": kind})
		reject_unchanged(blocked, "solid path " + kind)
	var outside: Dictionary = fixture()
	outside.features[0].range = 3
	reject_unchanged(outside, "out of bounds")
	var heavy: Dictionary = fixture()
	heavy.boxes[0].weight = 2
	reject_unchanged(heavy, "over capacity")
	var empty: Dictionary = fixture()
	empty.boxes[0].position = [3, 3, 0]
	reject_unchanged(empty, "empty mouth")
	for group: String in ["actors", "boxes", "rocks"]:
		for pos: Array in [[3, 2, 1], [4, 2, 0], [5, 2, 0]]:
			var occupied: Dictionary = fixture()
			if group == "rocks":
				occupied.required_features.insert(2, "falling_rocks")
				occupied.rocks = [{"id": "other", "map_id": "main", "position": pos}]
			else:
				var other: Dictionary = occupied[group][0].duplicate(true)
				other.id = "other"
				other.position = pos
				occupied[group].append(other)
			reject_unchanged(occupied, group + " loaded/path " + str(pos))
	var disabled: Dictionary = fixture()
	disabled.required_features.erase("spring_walls")
	reject_unchanged(disabled, "missing capability")
	var wrong: Dictionary = fixture()
	wrong.features[0].position = [2, 2, 1]
	reject_unchanged(wrong, "spring other height")
	wrong = fixture()
	wrong.features[0].map_id = "other_map"
	reject_unchanged(wrong, "spring other map")
	for command: Dictionary in [{"type": "spring", "direction": "N"}, {"type": "spring", "direction": "L"}, {"type": "spring", "direction": "R", "extra": true}, {"type": "move", "direction": "R"}]:
		state = Rules.build_initial_state(data)
		prepared = Spring.prepare(data, state, command)
		check(not prepared.accepted and Rules.fingerprint(prepared.state) == Rules.fingerprint(state), "prepare rejects invalid command " + str(command))
	print("SPRING_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func reject_unchanged(data: Dictionary, label: String) -> void:
	var state: Dictionary = Rules.build_initial_state(data)
	var before: String = Rules.fingerprint(state)
	var result: Dictionary = Spring.prepare(data, state, COMMAND)
	check(not result.accepted and not result.reason.is_empty() and result.events.is_empty() and Rules.fingerprint(result.state) == before and Rules.fingerprint(state) == before, "prepare rejection immutable: " + label)
	result = Rules.apply_command(data, state, COMMAND)
	check(not result.accepted and result.events.is_empty() and Rules.fingerprint(result.state) == before and Rules.fingerprint(state) == before, "public rejection immutable: " + label)

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.id = "spring_test"
	data.required_features = ["voxel_grid", "voxel_height", "spring_walls"]
	var voxels: Array = []
	for y: int in range(6):
		for x: int in range(6):
			voxels.append({"position": [x, y, -1], "kind": "stone"})
	voxels.append({"position": [2, 2, 0], "kind": "wall"})
	data.maps = [{"id": "main", "bounds": {"width": 6, "depth": 6, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [1, 2, 0]
	data.boxes = [{"id": "box_1", "map_id": "main", "position": [3, 2, 0], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_1", "map_id": "main", "position": [4, 4, 0], "accept_tag": "neutral"}]
	data.features = [{"kind": "spring", "id": "spring_1", "map_id": "main", "position": [2, 2, 0], "direction": "R", "range": 2, "capacity": 1}]
	return data

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SPRING FAIL: " + message)
