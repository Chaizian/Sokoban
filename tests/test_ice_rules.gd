extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Ice = preload("res://scripts/core/ice_rules.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "fixture valid")
	var state: Dictionary = Rules.build_initial_state(data)
	state.actors[data.active_actor_id] = Vector3i(1, 2, 0)
	var events: Array[Dictionary] = [motion(data.active_actor_id, Vector3i(0, 2, 0), Vector3i(1, 2, 0))]
	var before: Dictionary = state.duplicate(true)
	var original_events: Array[Dictionary] = events.duplicate(true)
	var result: Dictionary = Ice.resolve(data, state, events)
	check(result.state.actors[data.active_actor_id] == Vector3i(4, 2, 0), "continuous ice stops on nonice exit")
	check(state == before and events == original_events, "resolver inputs unchanged")
	check(result.events.back() == {"type": "entity_slid", "id": data.active_actor_id, "map_id": "main", "group": "actors", "from": Vector3i(1, 2, 0), "to": Vector3i(4, 2, 0), "path": [Vector3i(2, 2, 0), Vector3i(3, 2, 0), Vector3i(4, 2, 0)]}, "complete ordered slide event")
	var expected: Dictionary = state.duplicate(true)
	expected.actors[data.active_actor_id] = Vector3i(4, 2, 0)
	check(result.state == expected, "only entity position changes")
	result.events[0].to = Vector3i.ZERO
	result.state.cell_overrides.main[Vector3i.ZERO] = "air"
	check(state == before and events == original_events, "returned structures deeply isolated")
	for kind: String in ["wall", "stone", "breakable", "actor", "box", "rock"]:
		var blocked: Dictionary = fixture()
		if kind in ["wall", "stone", "breakable"]:
			blocked.maps[0].voxels.append({"position": [3, 2, 0], "kind": kind})
		elif kind == "actor":
			var actor: Dictionary = blocked.actors[0].duplicate(true)
			actor.id = "other"
			actor.position = [3, 2, 0]
			blocked.actors.append(actor)
		elif kind == "box":
			blocked.boxes[0].position = [3, 2, 0]
		else:
			blocked.rocks = [{"id": "rock", "map_id": "main", "position": [3, 2, 0]}]
			blocked.required_features.insert(2, "falling_rocks")
		var blocked_state: Dictionary = Rules.build_initial_state(blocked)
		blocked_state.actors[data.active_actor_id] = Vector3i(1, 2, 0)
		result = Ice.resolve(blocked, blocked_state, events)
		check(result.state.actors[data.active_actor_id] == Vector3i(2, 2, 0), "stops before " + kind)
		check(result.state.boxes == blocked_state.boxes, "never pushes second box " + kind)
	var gap: Dictionary = fixture()
	gap.maps[0].voxels = gap.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [2, 2, -1])
	result = Ice.resolve(gap, state, events)
	check(result.state.actors[data.active_actor_id] == Vector3i(2, 2, 0) and not result.state.failed, "enters gap and stops before gravity")
	for variant: String in ["disabled", "nonice", "other_map", "other_height", "no_event", "diagonal", "vertical", "unrelated"]:
		var unchanged: Dictionary = fixture()
		var inputs: Array[Dictionary] = events.duplicate(true)
		match variant:
			"disabled": unchanged.required_features.erase("ice_floors")
			"nonice": unchanged.features = []
			"other_map":
				for feature: Dictionary in unchanged.features: feature.map_id = "other"
			"other_height":
				for feature: Dictionary in unchanged.features: feature.position[2] = 1
			"no_event": inputs.clear()
			"diagonal": inputs[0].from = Vector3i(0, 1, 0)
			"vertical": inputs[0].from = Vector3i(1, 2, -1)
			"unrelated": inputs[0].type = "entity_fell"
		result = Ice.resolve(unchanged, state, inputs)
		check(result.state == state and result.events == inputs, "no slide " + variant)
	for kind: String in ["box_pushed", "box_launched"]:
		var box_state: Dictionary = Rules.build_initial_state(data)
		box_state.boxes.box_1 = Vector3i(1, 2, 0)
		var box_events: Array[Dictionary] = [{"type": kind, "id": "box_1", "map_id": "main", "from": Vector3i(-1, 2, 0), "to": Vector3i(1, 2, 0)}]
		result = Ice.resolve(data, box_state, box_events)
		check(result.state.boxes.box_1 == Vector3i(4, 2, 0), "cardinal sign for " + kind)
		var loaded: Dictionary = data.duplicate(true)
		var top: Dictionary = loaded.actors[0].duplicate(true)
		top.id = "top"
		top.position = [1, 2, 1]
		loaded.actors.append(top)
		box_state.actors.top = Vector3i(1, 2, 1)
		result = Ice.resolve(loaded, box_state, box_events)
		check(result.state == box_state and result.events == box_events, "loaded box does not slide " + kind)
	var edge: Dictionary = fixture()
	for x: int in [4, 5]: edge.features.append(ice(x, 2))
	result = Ice.resolve(edge, state, events)
	check(result.state.actors[data.active_actor_id] == Vector3i(5, 2, 0), "bounds stop")
	public_checks()
	print("ICE_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func public_checks() -> void:
	var data: Dictionary = fixture()
	var initial: Dictionary = Rules.build_initial_state(data)
	var before: String = Rules.fingerprint(initial)
	var result: Dictionary = Rules.apply_command(data, initial, {"type": "move", "direction": "R"})
	check(result.accepted and result.state.actors[data.active_actor_id] == Vector3i(4, 2, 0), "public move slides")
	check(result.state.action_count == 1 and result.state.move_count == 1 and result.state.push_count == 0 and Rules.fingerprint(initial) == before, "public counts once and immutable")
	data.boxes[0].position = [1, 2, 0]
	initial = Rules.build_initial_state(data)
	result = Rules.apply_command(data, initial, {"type": "move", "direction": "R"})
	check(result.state.boxes.box_1 == Vector3i(4, 2, 0) and result.state.actors[data.active_actor_id] == Vector3i(3, 2, 0), "box slides first and player follows")
	check(result.events[2].group == "boxes" and result.events[3].group == "actors" and result.state.push_count == 1 and result.state.move_count == 1, "event order and single push")
	var session := Session.new()
	session.configure(data)
	before = Rules.fingerprint(session.state)
	check(session.perform({"type": "move", "direction": "R"}).accepted and session.undo() and Rules.fingerprint(session.state) == before, "undo restores whole sliding transaction")
	var gap: Dictionary = fixture()
	gap.maps[0].voxels = gap.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [2, 2, -1])
	result = Rules.apply_command(gap, Rules.build_initial_state(gap), {"type": "move", "direction": "R"})
	check(result.accepted and result.state.failed and result.state.actors[gap.active_actor_id].x == 2, "public gravity follows slide at first gap")
	gap = fixture()
	gap.maps[0].voxels = gap.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [1, 2, -1])
	result = Rules.apply_command(gap, Rules.build_initial_state(gap), {"type": "move", "direction": "R"})
	check(result.accepted and result.state.failed and result.state.actors[gap.active_actor_id].x == 1, "entering destroyed ice support falls before continuing horizontal slide")
	var climb: Dictionary = fixture()
	climb.maps[0].voxels.append({"position": [1, 2, 0], "kind": "stone"})
	for x: int in [2, 3, 4]: climb.maps[0].voxels.append({"position": [x, 2, 0], "kind": "stone"})
	for feature: Dictionary in climb.features: feature.position[2] = 1
	result = Rules.apply_command(climb, Rules.build_initial_state(climb), {"type": "climb", "direction": "R"})
	check(result.accepted and result.state.actors[climb.active_actor_id] == Vector3i(4, 2, 1), "climb preserves xy inertia at new height")

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.id = "ice_test"
	data.required_features = ["voxel_grid", "voxel_height", "ice_floors"]
	var voxels: Array = []
	for y: int in range(6):
		for x: int in range(6): voxels.append({"position": [x, y, -1], "kind": "stone"})
	data.maps = [{"id": "main", "bounds": {"width": 6, "depth": 6, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [0, 2, 0]
	data.boxes = [{"id": "box_1", "map_id": "main", "position": [5, 4, 0], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_1", "map_id": "main", "position": [4, 4, 0], "accept_tag": "neutral"}]
	data.features = [ice(1, 2), ice(2, 2), ice(3, 2)]
	return data

static func ice(x: int, y: int) -> Dictionary:
	return {"kind": "ice", "id": "ice_%d_%d" % [x, y], "map_id": "main", "position": [x, y, 0]}

static func motion(id: String, from: Vector3i, to: Vector3i) -> Dictionary:
	return {"type": "player_moved", "id": id, "map_id": "main", "from": from, "to": to}

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ICE FAIL: " + message)
