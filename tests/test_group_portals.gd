extends SceneTree
const Glue = preload("res://scripts/core/glue_rules.gd")
const Portal = preload("res://scripts/core/portal_rules.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const SPRING: Dictionary = {"type": "spring", "direction": "R"}
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "fixture valid: " + str(Loader.validate(data)))
	var state: Dictionary = bonded(data)
	var before: Dictionary = state.duplicate(true)
	var definition_before: Dictionary = data.duplicate(true)
	var result: Dictionary = Rules.apply_command(data, state, SPRING)
	check(result.accepted and result.state.boxes.a == Vector3i(7, 3, 0) and result.state.boxes.b == Vector3i(7, 4, 0), "public spring nonleader portal moves whole group")
	check(state == before and data == definition_before, "public inputs immutable")
	check(result.state.glue_groups == state.glue_groups and result.state.move_count == state.move_count and result.state.push_count == state.push_count and result.state.action_count == state.action_count + 1, "group and counters preserved")
	var teleports: Array = result.events.filter(func(e: Dictionary) -> bool: return e.type == "entity_teleported")
	check(teleports.size() == 2 and teleports[0].id == "a" and teleports[1].id == "b", "exactly one teleport per member sorted")
	if teleports.size() == 2:
		check(teleports[0].group == "boxes" and teleports[0].group_id == "a" and teleports[0].map_id == "main" and teleports[0].pair_id == "p" and teleports[0].from == Vector3i(5, 2, 0) and teleports[0].to == Vector3i(7, 3, 0), "event contract")
	var session := Session.new()
	session.configure(data)
	session.state = state.duplicate(true)
	check(session.perform(SPRING).accepted and session.undo() and session.state == before and Rules.fingerprint(session.state) == Rules.fingerprint(before) and session.history.is_empty(), "public complete undo")
	var blocked: Dictionary = data.duplicate(true)
	blocked.maps[0].voxels.append({"position": [7, 3, 0], "kind": "stone"})
	reject_public(blocked, state, "blocked_portal_exit")
	blocked = data.duplicate(true)
	blocked.features[2].position = [8, 0, 0]
	reject_public(blocked, state, "blocked_portal_exit")
	blocked = data.duplicate(true)
	blocked.features.append(portal("in2", "q", [5, 2, 0]))
	blocked.features.append(portal("out2", "q", [6, 2, 0]))
	reject_public(blocked, state, "ambiguous_group_portal")
	# 同时入口且位移一致时接受，不能根据首个事件遗漏其他入口。
	blocked.features[5].position = [7, 3, 0]
	result = Rules.apply_command(blocked, state, SPRING)
	check(result.accepted and result.state.boxes.b == Vector3i(7, 4, 0), "matching multiple entry deltas")
	var high: Dictionary = data.duplicate(true)
	high.features[2].position = [7, 4, 2]
	result = Rules.apply_command(high, state, SPRING)
	check(result.accepted and result.state.boxes.a == Vector3i(7, 3, 0) and result.state.boxes.b == Vector3i(7, 4, 0), "cross height then group gravity")
	check(result.events.any(func(e: Dictionary) -> bool: return e.type == "entity_teleported" and e.to.z == 2) and result.events.any(func(e: Dictionary) -> bool: return e.type == "entity_fell"), "height teleport and landing events")
	# 仅leader运动事件仍扫描全组最终格，且允许目的地重合本组旧占位。
	var landed: Dictionary = state.duplicate(true)
	landed.boxes.a = Vector3i(5, 2, 0)
	landed.boxes.b = Vector3i(5, 3, 0)
	var motions: Array[Dictionary] = [{"type": "box_launched", "id": "a", "map_id": "main"}]
	var overlap: Dictionary = data.duplicate(true)
	overlap.features[2].position = [5, 4, 0]
	result = Portal.resolve(overlap, landed, motions)
	check(result.accepted and result.state.boxes.a == Vector3i(5, 3, 0) and result.state.boxes.b == Vector3i(5, 4, 0), "self occupancy ignored")
	var again: Dictionary = Portal.resolve(overlap, result.state, result.events)
	check(again.accepted and again.state == result.state and again.events == result.events, "transported group no rebound")
	var loaded: Dictionary = landed.duplicate(true)
	loaded.actors[loaded.active_actor_id] = Vector3i(5, 3, 1)
	reject_resolve(data, loaded, motions, "loaded_box")
	loaded = landed.duplicate(true)
	loaded.glue_groups.a.anchor = "glue_1"
	reject_resolve(data, loaded, motions, "glued_box")
	loaded = landed.duplicate(true)
	loaded.actors[loaded.active_actor_id] = Vector3i(7, 3, 0)
	reject_resolve(data, loaded, motions, "blocked_portal_exit")
	for kind: String in ["box_moved", "box_pushed", "box_launched", "entity_slid"]:
		motions[0].type = kind
		motions[0].group = "boxes"
		result = Portal.resolve(data, landed, motions)
		check(result.accepted and result.state.boxes.b == Vector3i(7, 4, 0) and landed.boxes.b == Vector3i(5, 3, 0), "motion aggregation " + kind)
	# 单箱仍按原规则传送，玩家也不受胶组分支影响。
	loaded = landed.duplicate(true)
	loaded.glue_groups.clear()
	motions[0].id = "b"
	result = Portal.resolve(data, loaded, motions)
	check(result.accepted and result.state.boxes.b == Vector3i(7, 4, 0) and result.state.boxes.a == loaded.boxes.a, "singleton regression")
	loaded.boxes.b = Vector3i(6, 5, 0)
	loaded.actors[loaded.active_actor_id] = Vector3i(5, 3, 0)
	motions = [{"type": "player_moved", "id": loaded.active_actor_id, "map_id": "main"}]
	result = Portal.resolve(data, loaded, motions)
	check(result.accepted and result.state.actors[loaded.active_actor_id] == Vector3i(7, 4, 0), "actor regression")
	print("GROUP_PORTALS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func reject_public(data: Dictionary, state: Dictionary, reason: String) -> void:
	var before: Dictionary = state.duplicate(true)
	var result: Dictionary = Rules.apply_command(data, state, SPRING)
	check(not result.accepted and result.reason == reason and result.state == before and state == before and result.events.is_empty(), "public rollback " + reason)

func reject_resolve(data: Dictionary, state: Dictionary, events: Array[Dictionary], reason: String) -> void:
	var before: Dictionary = state.duplicate(true)
	var original_events: Array[Dictionary] = events.duplicate(true)
	var result: Dictionary = Portal.resolve(data, state, events)
	check(not result.accepted and result.reason == reason and result.state == before and state == before and events == original_events and result.events.is_empty(), "resolve atomic " + reason)

func bonded(data: Dictionary) -> Dictionary:
	var result: Dictionary = Glue.prepare(data, Rules.build_initial_state(data), {"type": "glue", "direction": "R"})
	check(result.accepted and result.state.glue_groups.a.members == ["a", "b"], "prepare bond")
	result.state.actors[result.state.active_actor_id] = Vector3i(1, 3, 0)
	return result.state

func portal(id: String, pair_id: String, position: Array) -> Dictionary:
	return {"id": id, "kind": "portal", "pair_id": pair_id, "map_id": "main", "position": position}

func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.id = "group_portal_test"
	data.required_features = ["voxel_grid", "voxel_height", "spring_walls", "portal_tiles", "glue_boxes"]
	var voxels: Array = []
	for y: int in range(7):
		for x: int in range(9): voxels.append({"position": [x, y, -1], "kind": "stone"})
	voxels.append({"position": [2, 2, 0], "kind": "wall"})
	voxels.append({"position": [2, 3, 0], "kind": "wall"})
	data.maps = [{"id": "main", "bounds": {"width": 9, "depth": 7, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [1, 2, 0]
	data.boxes = [{"id": "a", "map_id": "main", "position": [3, 2, 0], "tag": "neutral", "weight": 1, "handles": []}, {"id": "b", "map_id": "main", "position": [3, 3, 0], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "ga", "map_id": "main", "position": [8, 4, 0], "accept_tag": "neutral"}, {"id": "gb", "map_id": "main", "position": [8, 5, 0], "accept_tag": "neutral"}]
	data.features = [{"id": "glue_1", "kind": "glue", "map_id": "main", "position": [2, 2, 0], "direction": "R", "mode": "bond"}, portal("in", "p", [5, 3, 0]), portal("out", "p", [7, 4, 0]), {"id": "spring_1", "kind": "spring", "map_id": "main", "position": [2, 3, 0], "direction": "R", "range": 2, "capacity": 2}]
	return data

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GROUP_PORTAL FAIL: " + message)



