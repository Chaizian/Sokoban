extends SceneTree
const Portal = preload("res://scripts/core/portal_rules.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	pure_checks()
	public_checks()
	print("PORTAL_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func pure_checks() -> void:
	var data: Dictionary = fixture()
	var actor: String = data.active_actor_id
	var state: Dictionary = Rules.build_initial_state(data)
	state.actors[actor] = Vector3i(1, 2, 0)
	var events: Array[Dictionary] = [motion("player_moved", actor)]
	var before: Dictionary = state.duplicate(true)
	var input_events: Array[Dictionary] = events.duplicate(true)
	var result: Dictionary = Portal.resolve(data, state, events)
	var expected: Dictionary = state.duplicate(true)
	expected.actors[actor] = Vector3i(4, 2, 0)
	check(result.accepted and result.state == expected, "only position changes")
	check(result.events.back() == {"type": "entity_teleported", "group": "actors", "id": actor, "map_id": "main", "from": Vector3i(1, 2, 0), "to": Vector3i(4, 2, 0), "pair_id": "pair_a"}, "exact event")
	check(state == before and events == input_events, "pure inputs")
	var repeated: Dictionary = Portal.resolve(data, result.state, result.events)
	check(repeated.state == result.state and repeated.events == result.events, "same command never rebounds")
	var none: Array[Dictionary] = []
	check(Portal.resolve(data, result.state, none).state == result.state, "stationary endpoint does not rebound")
	result.state.cell_overrides.main[Vector3i.ZERO] = "air"
	result.events[0].id = "changed"
	check(state == before and events == input_events, "deep copy isolation")
	for kind: String in ["player_climbed", "box_pushed", "box_launched", "entity_slid"]:
		var group: String = "boxes" if kind.begins_with("box") else "actors"
		var id: String = "box_1" if group == "boxes" else actor
		var current: Dictionary = Rules.build_initial_state(data)
		current[group][id] = Vector3i(1, 2, 0)
		var motions: Array[Dictionary] = [motion(kind, id)]
		if kind == "entity_slid": motions[0].group = group
		result = Portal.resolve(data, current, motions)
		check(result.accepted and result.state[group][id] == Vector3i(4, 2, 0), "motion " + kind)
		current[group][id] = Vector3i(2, 2, 0)
		check(Portal.resolve(data, current, motions).state == current, "passes portal without stopping " + kind)
	for blocker: String in ["wall", "actor", "box", "bounds"]:
		var blocked: Dictionary = fixture()
		match blocker:
			"wall": blocked.maps[0].voxels.append({"position": [4, 2, 0], "kind": "wall"})
			"actor":
				var other: Dictionary = blocked.actors[0].duplicate(true)
				other.id = "other"
				other.position = [4, 2, 0]
				blocked.actors.append(other)
			"box": blocked.boxes[0].position = [4, 2, 0]
			"bounds": blocked.features[1].position = [9, 2, 0]
		var current: Dictionary = Rules.build_initial_state(blocked)
		current.actors[actor] = Vector3i(1, 2, 0)
		result = Portal.resolve(blocked, current, events)
		check(not result.accepted and result.state == current and result.events.is_empty(), "reject exit " + blocker)
	var loaded: Dictionary = state.duplicate(true)
	loaded.boxes.box_1 = Vector3i(1, 2, 0)
	loaded.actors[actor] = Vector3i(1, 2, 1)
	var box_events: Array[Dictionary] = [motion("box_pushed", "box_1")]
	result = Portal.resolve(data, loaded, box_events)
	check(not result.accepted and result.reason == "loaded_box" and result.state == loaded, "reject loaded box")
	var disabled: Dictionary = data.duplicate(true)
	disabled.required_features.erase("portal_tiles")
	check(Portal.resolve(disabled, state, events).state == state, "capability required")
	var high: Dictionary = fixture()
	high.features[1].position = [4, 2, 2]
	result = Portal.resolve(high, state, events)
	check(result.state.actors[actor] == Vector3i(4, 2, 2) and not result.state.failed, "cross height without gravity")
	# 事件输入玩家在先，输出仍须箱子优先。
	var ordered: Dictionary = fixture()
	ordered.features.append_array([tile("c", [2, 2, 0], "pair_b"), tile("d", [5, 2, 0], "pair_b")])
	var both: Dictionary = Rules.build_initial_state(ordered)
	both.boxes.box_1 = Vector3i(2, 2, 0)
	both.actors[actor] = Vector3i(1, 2, 0)
	var both_events: Array[Dictionary] = [motion("player_moved", actor), motion("box_pushed", "box_1")]
	result = Portal.resolve(ordered, both, both_events)
	check(result.accepted and result.events[2].group == "boxes" and result.events[3].group == "actors", "boxes before actors")

	var rollback: Dictionary = ordered.duplicate(true)
	rollback.boxes.append({"id": "blocker", "map_id": "main", "position": [4, 2, 0], "tag": "neutral", "weight": 1, "handles": []})
	var rollback_state: Dictionary = Rules.build_initial_state(rollback)
	rollback_state.actors[actor] = Vector3i(1, 2, 0)
	rollback_state.boxes.box_1 = Vector3i(2, 2, 0)
	result = Portal.resolve(rollback, rollback_state, both_events)
	check(not result.accepted and result.state == rollback_state and result.events.is_empty(), "later actor rejection discards earlier box teleport")
	var stable: Dictionary = fixture()
	var second: Dictionary = stable.actors[0].duplicate(true)
	second.id = "aaa"
	second.position = [2, 2, 0]
	stable.actors.append(second)
	stable.features.append_array([tile("c", [2, 2, 0], "pair_b"), tile("d", [5, 2, 0], "pair_b")])
	var stable_state: Dictionary = Rules.build_initial_state(stable)
	stable_state.actors[actor] = Vector3i(1, 2, 0)
	var stable_events: Array[Dictionary] = [motion("player_moved", actor), motion("player_moved", "aaa")]
	result = Portal.resolve(stable, stable_state, stable_events)
	check(result.accepted and result.events[2].id == "aaa" and result.events[3].id == actor, "same group sorted by stable ID")

func public_checks() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "portal fixture validates")
	var actor: String = data.active_actor_id
	var initial: Dictionary = Rules.build_initial_state(data)
	var result: Dictionary = Rules.apply_command(data, initial, {"type": "move", "direction": "R"})
	check(result.accepted and result.state.actors[actor] == Vector3i(4, 2, 0), "public enter")
	check(result.state.move_count == 1 and result.state.action_count == 1 and result.state.push_count == 0, "counts once")
	result = Rules.apply_command(data, result.state, {"type": "move", "direction": "D"})
	check(result.state.actors[actor] == Vector3i(4, 3, 0), "next command leaves endpoint")
	result = Rules.apply_command(data, result.state, {"type": "move", "direction": "U"})
	check(result.state.actors[actor] == Vector3i(1, 2, 0), "reentry teleports back")
	var session := Session.new()
	session.configure(data)
	var fingerprint: String = Rules.fingerprint(session.state)
	check(session.perform({"type": "move", "direction": "R"}).accepted and session.undo() and Rules.fingerprint(session.state) == fingerprint, "whole state undo")
	session.perform({"type": "move", "direction": "R"})
	session.restart()
	check(Rules.fingerprint(session.state) == fingerprint and session.history.is_empty(), "whole state restart")
	data.boxes[0].position = [1, 2, 0]
	data.features[0].position = [2, 2, 0]
	initial = Rules.build_initial_state(data)
	result = Rules.apply_command(data, initial, {"type": "move", "direction": "R"})
	check(result.accepted and result.state.boxes.box_1 == Vector3i(4, 2, 0) and result.state.push_count == 1, "public box push")
	data.maps[0].voxels.append({"position": [4, 2, 0], "kind": "stone"})
	initial = Rules.build_initial_state(data)
	result = Rules.apply_command(data, initial, {"type": "move", "direction": "R"})
	check(not result.accepted and result.state == initial and result.events.is_empty(), "blocked exit rolls back move push and counts")
	var flight: Dictionary = fixture()
	flight.required_features.insert(2, "spring_walls")
	flight.maps[0].voxels.append({"position": [0, 1, 0], "kind": "wall"})
	flight.features.append({"id": "spring", "kind": "spring", "map_id": "main", "position": [0, 1, 0], "direction": "R", "range": 2, "capacity": 1})
	flight.features[0].position = [3, 1, 0]
	flight.boxes[0].position = [1, 1, 0]
	flight.actors[0].position = [0, 2, 0]
	result = Rules.apply_command(flight, Rules.build_initial_state(flight), {"type": "spring", "direction": "U"})
	check(result.accepted and result.state.boxes.box_1 == Vector3i(4, 2, 0), "flight lands on portal")
	check(result.state.actors[actor] == Vector3i(0, 2, 0) and result.state.move_count == 0 and result.state.action_count == 1, "flight only moves cargo counts once")
	var elevated: Dictionary = fixture()
	elevated.required_features.insert(2, "voxel_collapse")
	elevated.features[1].position = [4, 2, 2]
	elevated.maps[0].voxels.append({"position": [4, 2, 1], "kind": "breakable"})
	check(Loader.validate(elevated).ok, "elevated portal has valid fixed support")
	initial = Rules.build_initial_state(elevated)
	result = Rules.apply_command(elevated, initial, {"type": "move", "direction": "R"})
	check(result.accepted and not result.state.failed and result.state.actors[actor] == Vector3i(4, 2, 2), "public cross-height transit settles on raised floor")
	initial.cell_overrides.main[Vector3i(4, 2, 1)] = "air"
	result = Rules.apply_command(elevated, initial, {"type": "move", "direction": "R"})
	check(result.accepted and not result.state.failed and result.state.actors[actor] == Vector3i(4, 2, 0), "transit over destroyed exit support falls using public gravity")

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.required_features = ["voxel_grid", "voxel_height", "portal_tiles"]
	var voxels: Array = []
	for y: int in range(6):
		for x: int in range(6): voxels.append({"position": [x, y, -1], "kind": "stone"})
	data.maps = [{"id": "main", "bounds": {"width": 6, "depth": 6, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [0, 2, 0]
	data.boxes = [{"id": "box_1", "map_id": "main", "position": [5, 4, 0], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_1", "map_id": "main", "position": [4, 4, 0], "accept_tag": "neutral"}]
	data.features = [tile("a", [1, 2, 0], "pair_a"), tile("b", [4, 2, 0], "pair_a")]
	return data

static func tile(id: String, position: Array, pair: String) -> Dictionary:
	return {"id": id, "kind": "portal", "map_id": "main", "position": position, "pair_id": pair}

static func motion(kind: String, id: String) -> Dictionary:
	return {"type": kind, "id": id, "map_id": "main", "from": Vector3i(0, 2, 0), "to": Vector3i(1, 2, 0)}

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PORTAL FAIL: " + message)


