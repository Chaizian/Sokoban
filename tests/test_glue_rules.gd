extends SceneTree
const Glue = preload("res://scripts/core/glue_rules.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const COMMAND: Dictionary = {"type": "glue", "direction": "R"}
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	var state: Dictionary = Rules.build_initial_state(data)
	var before: Dictionary = state.duplicate(true)
	var result: Dictionary = Glue.prepare(data, state, COMMAND)
	check(result.accepted and result.state.glue_groups.a.members == ["a", "b"], "bond stable sorted members")
	check(state == before and result.state.boxes == state.boxes and result.state.action_count == 0, "prepare pure without counters")
	check(Glue.members(state, "a") == ["a"], "singleton fallback")
	state = result.state
	result = Glue.prepare(data, state, COMMAND)
	check(result.accepted and result.state.glue_groups.is_empty() and result.events[0].type == "box_released", "release whole group")
	check(state.glue_groups.size() == 1, "release does not alias input")
	result = Glue.prepare_launch(data, state, "b", Vector3i.RIGHT, 2, 2)
	check(result.accepted and result.state.boxes.a == Vector3i(5, 2, 0) and result.state.boxes.b == Vector3i(5, 3, 0), "whole group launch")
	check(result.events.size() == 2 and result.events[0].id == "a" and result.events[0].path == [Vector3i(4, 2, 0), Vector3i(5, 2, 0)], "deterministic launch path events")
	reject_launch(data, state, 1, "spring_over_capacity")
	var blocked: Dictionary = data.duplicate(true)
	blocked.maps[0].voxels.append({"position": [4, 3, 0], "kind": "stone"})
	reject_launch(blocked, state, 2, "blocked_spring_path")
	var loaded: Dictionary = state.duplicate(true)
	loaded.actors[loaded.active_actor_id] = Vector3i(3, 3, 1)
	reject_launch(data, loaded, 2, "loaded_box")
	for kind: String in ["ice", "portal"]:
		blocked = data.duplicate(true)
		blocked.features.append({"id": "surface", "kind": kind, "map_id": "main", "position": [5, 3, 0]})
		result = Glue.prepare_launch(blocked, state, "a", Vector3i.RIGHT, 2, 2)
		check(result.accepted and result.state.boxes.a == Vector3i(5, 2, 0) and result.state.boxes.b == Vector3i(5, 3, 0), "surface landing preserves whole group before shared surface resolver: " + kind)
	var inline: Dictionary = state.duplicate(true)
	inline.boxes.b = Vector3i(4, 2, 0)
	result = Glue.prepare_launch(data, inline, "a", Vector3i.RIGHT, 2, 2)
	check(result.accepted and result.state.boxes.b == Vector3i(6, 2, 0), "ignore own group occupancy")
	var anchor: Dictionary = data.duplicate(true)
	anchor.features[0].mode = "anchor"
	result = Glue.prepare(anchor, before, COMMAND)
	check(result.accepted and result.state.glue_groups.a.anchor == "glue_1" and result.state.glue_groups.a.members == ["a"], "anchor singleton")
	reject_launch(anchor, result.state, 2, "glued_box")
	var fixed: Dictionary = result.state
	fixed.boxes.a.z = 2
	result = Glue.fall_group(anchor, fixed, "a")
	check(not result.failed and result.state == fixed and result.events.is_empty(), "anchor resists gravity")
	var elevated: Dictionary = state.duplicate(true)
	elevated.boxes.a.z = 2
	elevated.boxes.b.z = 2
	var elevated_before: Dictionary = elevated.duplicate(true)
	result = Glue.fall_group(data, elevated, "a")
	check(not result.failed and result.state.boxes.a.z == 0 and result.state.boxes.b.z == 0 and result.events.size() == 2, "whole group falls to floor")
	check(elevated == elevated_before and not result.state.failed, "fall pure and does not set failure status")
	blocked = data.duplicate(true)
	blocked.maps[0].voxels.append({"position": [3, 2, 1], "kind": "stone"})
	result = Glue.fall_group(blocked, elevated, "a")
	check(not result.failed and result.state == elevated, "cantilever one support holds entire group")
	var abyss: Dictionary = data.duplicate(true)
	abyss.maps[0].voxels = []
	result = Glue.fall_group(abyss, elevated, "a")
	check(result.failed and result.reason == "fell_out" and result.id == "a" and result.state.boxes.a.z == -1 and result.state.boxes.b.z == -1, "fall retains last legal whole-group state")
	blocked = abyss.duplicate(true)
	blocked.required_features.insert(2, "hazard_jets")
	blocked.hazards = [{"id": "jet", "map_id": "main", "position": [3, 3, 0]}]
	result = Glue.fall_group(blocked, elevated, "a")
	check(result.failed and result.reason == "blocked_fall" and result.state.boxes.a.z == 1, "nozzle blocks entire fall")
	loaded = elevated.duplicate(true)
	loaded.actors[loaded.active_actor_id] = Vector3i(3, 3, 0)
	result = Glue.fall_group(abyss, loaded, "a")
	check(result.failed and result.reason == "crushed" and result.state.boxes.a.z == 1, "actor below crushed without partial step")
	loaded = before.duplicate(true)
	loaded.glue_groups = {"b": {"members": ["b"], "anchor": ""}}
	result = Glue.prepare(data, loaded, COMMAND)
	check(not result.accepted and result.reason == "touches_existing_group" and result.state == loaded, "reject touching existing group atomically")
	loaded = before.duplicate(true)
	loaded.boxes.b = Vector3i(6, 3, 0)
	result = Glue.prepare(data, loaded, COMMAND)
	check(not result.accepted and result.reason == "not_enough_boxes", "bond needs two")
	for command: Dictionary in [{"type": "move", "direction": "R"}, {"type": "glue", "direction": "X"}, {"type": "glue", "direction": "R", "extra": 1}]:
		result = Glue.prepare(data, before, command)
		check(not result.accepted and result.state == before and result.events.is_empty(), "invalid command immutable")
	var edge: Dictionary = state.duplicate(true)
	edge.boxes.b = Vector3i(8, 3, 0)
	reject_launch(data, edge, 2, "blocked_spring_path")
	var single: Dictionary = before.duplicate(true)
	result = Glue.prepare_launch(data, single, "a", Vector3i.RIGHT, 2, 1)
	check(result.accepted and result.state.boxes.b == single.boxes.b, "singleton launch leaves other boxes unchanged")
	var weighted: Dictionary = data.duplicate(true)
	weighted.boxes[1].weight = 2
	reject_launch(weighted, state, 2, "spring_over_capacity")
	var wrong: Dictionary = data.duplicate(true)
	wrong.required_features.erase("glue_boxes")
	result = Glue.prepare(wrong, before, COMMAND)
	check(not result.accepted and result.state == before, "capability required")
	for field: String in ["map_id", "position"]:
		wrong = data.duplicate(true)
		if field == "map_id": wrong.features[0].map_id = "elsewhere"
		else: wrong.features[0].position = [2, 2, 1]
		result = Glue.prepare(wrong, before, COMMAND)
		check(not result.accepted and result.state == before, "trigger same map and height: " + field)
	var copy_probe: Dictionary = Glue.prepare(data, before, COMMAND).state
	copy_probe.glue_groups.a.members.append("probe")
	check(before == Rules.build_initial_state(data), "nested group arrays isolated from input")
	# 公共入口若未集成，明确打印待测，不把单模块测试当成集成证据。
	if Loader.validate(data).ok:
		result = Rules.apply_command(data, before, COMMAND)
		check(result.accepted and result.state.action_count == 1 and result.state.glue_groups.has("a"), "public glue counts once")
		var session := Session.new()
		session.configure(data)
		check(session.perform(COMMAND).accepted and session.undo() and Rules.fingerprint(session.state) == Rules.fingerprint(before), "public undo restores full hash")
		var release_data: Dictionary = data.duplicate(true)
		release_data.maps[0].voxels.append({"position": [2, 2, 2], "kind": "wall"})
		var release_state: Dictionary = elevated.duplicate(true)
		release_state.actors[release_state.active_actor_id] = Vector3i(1, 2, 2)
		release_data.features[0].position = [2, 2, 2]
		result = Rules.apply_command(release_data, release_state, COMMAND)
		check(result.accepted and result.state.glue_groups.is_empty() and result.state.boxes.a.z == 0 and result.state.boxes.b.z == 0, "public release settles separated boxes")
	else:
		print("GLUE PUBLIC: needs validation (Loader contract not integrated)")
	print("GLUE_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func reject_launch(data: Dictionary, state: Dictionary, capacity: int, reason: String) -> void:
	var before: Dictionary = state.duplicate(true)
	var result: Dictionary = Glue.prepare_launch(data, state, "a", Vector3i.RIGHT, 2, capacity)
	check(not result.accepted and result.reason == reason and result.events.is_empty() and result.state == before and state == before, "launch rejection immutable: " + reason)

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.id = "glue_test"
	data.required_features = ["voxel_grid", "voxel_height", "glue_boxes"]
	var voxels: Array = []
	for y: int in range(7):
		for x: int in range(9): voxels.append({"position": [x, y, -1], "kind": "stone"})
	voxels.append({"position": [2, 2, 0], "kind": "wall"})
	data.maps = [{"id": "main", "bounds": {"width": 9, "depth": 7, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [1, 2, 0]
	data.boxes = [{"id": "a", "map_id": "main", "position": [3, 2, 0], "tag": "neutral", "weight": 1, "handles": []}, {"id": "b", "map_id": "main", "position": [3, 3, 0], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_a", "map_id": "main", "position": [7, 4, 0], "accept_tag": "neutral"}, {"id": "goal_b", "map_id": "main", "position": [7, 5, 0], "accept_tag": "neutral"}]
	data.features = [{"kind": "glue", "id": "glue_1", "map_id": "main", "position": [2, 2, 0], "direction": "R", "mode": "bond"}]
	return data

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GLUE FAIL: " + message)

