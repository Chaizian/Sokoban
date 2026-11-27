extends SceneTree
const Rules = preload("res://scripts/core/rule_engine.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Ice = preload("res://scripts/core/ice_rules.gd")
const Session = preload("res://scripts/game/game_session.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "group ice fixture validates")
	var state: Dictionary = bonded(data)
	var initial: String = Rules.fingerprint(state)
	var result: Dictionary = Rules.apply_command(data, state, {"type": "spring", "direction": "U"})
	check(result.accepted and result.state.boxes.a == Vector3i(8, 2, 0) and result.state.boxes.b == Vector3i(8, 3, 0), "launch and slide rigidly to ordinary floor")
	check(result.state.completed and result.state.action_count == 2 and result.state.push_count == 0, "whole slide belongs to one launch transaction")
	check(result.state.glue_groups == state.glue_groups and Rules.fingerprint(state) == initial, "bonds and input unchanged")
	check(result.events.filter(func(e: Dictionary) -> bool: return e.type == "entity_slid").size() == 2, "both members emit slide events")
	var mixed: Dictionary = fixture()
	mixed.features = mixed.features.filter(func(f: Dictionary) -> bool: return f.id != "ice_6_3")
	result = Rules.apply_command(mixed, bonded(mixed), {"type": "spring", "direction": "U"})
	check(result.accepted and result.state.boxes.a == Vector3i(6, 2, 0) and result.state.boxes.b == Vector3i(6, 3, 0), "one member leaving ice brakes entire group")
	mixed = fixture()
	mixed.features = mixed.features.filter(func(f: Dictionary) -> bool: return f.id != "ice_4_3")
	result = Rules.apply_command(mixed, bonded(mixed), {"type": "spring", "direction": "U"})
	check(result.accepted and result.state.boxes.a.x == 4 and result.state.boxes.b.x == 4, "partial icy landing does not split group")
	var blocked: Dictionary = fixture()
	blocked.maps[0].voxels.append({"position": [6, 3, 0], "kind": "wall"})
	result = Rules.apply_command(blocked, bonded(blocked), {"type": "spring", "direction": "U"})
	check(result.accepted and result.state.boxes.a.x == 5 and result.state.boxes.b.x == 5, "one blocked lane stops both before obstacle")
	var gap: Dictionary = fixture()
	gap.maps[0].voxels = gap.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [6, 3, -1])
	result = Rules.apply_command(gap, bonded(gap), {"type": "spring", "direction": "U"})
	check(result.accepted and not result.state.failed and result.state.boxes.a.x == 6 and result.state.boxes.b == Vector3i(6, 3, 0), "one unsupported icy contact stops slide while rigid support holds group")
	var inline: Dictionary = state.duplicate(true)
	inline.boxes.b = Vector3i(3, 2, 0)
	var prepared: Dictionary = load("res://scripts/core/glue_rules.gd").prepare_launch(data, inline, "a", Vector3i.RIGHT, 2, 2)
	var events: Array[Dictionary] = []
	events.assign(prepared.events)
	result = Ice.resolve(data, prepared.state, events)
	check(result.state.boxes.a == Vector3i(7, 2, 0) and result.state.boxes.b == Vector3i(8, 2, 0), "sliding ignores own former member occupancy")
	var session := Session.new()
	session.configure(data)
	session.state = state.duplicate(true)
	check(session.perform({"type": "spring", "direction": "U"}).accepted and session.undo() and Rules.fingerprint(session.state) == initial, "combined launch slide undoes complete state")
	print("GROUP_ICE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

static func bonded(data: Dictionary) -> Dictionary:
	var state: Dictionary = Rules.build_initial_state(data)
	state = Rules.apply_command(data, state, {"type": "glue", "direction": "L"}).state
	state.actors.actor_1 = Vector3i(1, 3, 0)
	return state

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.id = "group_ice_test"
	data.required_features = ["voxel_grid", "voxel_height", "spring_walls", "ice_floors", "glue_boxes"]
	var voxels: Array = []
	for y: int in range(7):
		for x: int in range(12): voxels.append({"position": [x, y, -1], "kind": "stone"})
	for cell: Array in [[1, 2, 0], [2, 1, 0]]: voxels.append({"position": cell, "kind": "wall"})
	data.maps = [{"id": "main", "bounds": {"width": 12, "depth": 7, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [3, 1, 0]
	data.boxes = [{"id": "a", "map_id": "main", "position": [2, 2, 0], "tag": "neutral", "weight": 1, "handles": []}, {"id": "b", "map_id": "main", "position": [2, 3, 0], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_a", "map_id": "main", "position": [8, 2, 0], "accept_tag": "neutral"}, {"id": "goal_b", "map_id": "main", "position": [8, 3, 0], "accept_tag": "neutral"}]
	data.features = [{"id": "spring", "kind": "spring", "map_id": "main", "position": [1, 2, 0], "direction": "R", "range": 2, "capacity": 2}, {"id": "glue", "kind": "glue", "map_id": "main", "position": [2, 1, 0], "direction": "D", "mode": "bond"}]
	for y: int in [2, 3]:
		for x: int in range(4, 8): data.features.append({"id": "ice_%d_%d" % [x, y], "kind": "ice", "map_id": "main", "position": [x, y, 0]})
	return data

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GROUP ICE FAIL: " + message)
