extends SceneTree
const Rules = preload("res://scripts/core/rule_engine.gd")
const Element = preload("res://scripts/core/element_rules.gd")
const Session = preload("res://scripts/game/game_session.gd")
var checks: int = 0
var failures: int = 0

static func fixture() -> Dictionary:
	var voxels: Array = []
	for y: int in range(6):
		for x: int in range(7): voxels.append({"position": [x, y, -1], "kind": "stone"})
	voxels.append({"position": [4, 2, 0], "kind": "lava"})
	return {"schema_version": 3, "ruleset": "sokoban", "rules_version": 2, "id": "water_test", "revision": 1, "title": "Water", "required_features": ["voxel_grid", "voxel_height", "water_elements"], "root_map_id": "main", "maps": [{"id": "main", "bounds": {"width": 7, "depth": 6, "min_h": -1, "height": 6}, "voxels": voxels}], "actors": [{"id": "actor", "map_id": "main", "position": [1, 2, 0], "base_strength": 1, "abilities": []}], "active_actor_id": "actor", "boxes": [{"id": "water", "map_id": "main", "position": [2, 2, 0], "tag": "neutral", "weight": 1, "handles": [], "element": "water"}], "goals": [{"id": "goal", "map_id": "main", "position": [5, 2, 0], "accept_tag": "neutral"}], "features": [], "gates": [], "pickups": [], "containers": [], "initial_inventory": {"actor": {"wall_bomb": 0, "power_charge": 0}}}

func _initialize() -> void:
	var data: Dictionary = fixture()
	var session := Session.new()
	session.configure(data)
	var before: String = Rules.fingerprint(session.state)
	var result: Dictionary = session.perform({"type": "move", "direction": "R"})
	check(result.accepted and not session.state.failed and session.state.cell_overrides.main[Vector3i(4, 2, 0)] == "stone", "public push cools")
	check(result.events.filter(func(e: Dictionary) -> bool: return e.type == "voxel_cooled").size() == 1, "two passes emit once")
	check(session.undo() and Rules.fingerprint(session.state) == before, "full transaction undo")
	check(not session.perform({"type": "invalid", "direction": "R"}).accepted and session.history.is_empty() and Rules.fingerprint(session.state) == before, "reject changes nothing")
	var state: Dictionary = Rules.build_initial_state(data)
	state.boxes.water = Vector3i(3, 2, 0)
	var original: Dictionary = state.duplicate(true)
	var events: Array[Dictionary] = [{"type": "prior", "payload": {"x": 1}}]
	result = Element.resolve(data, state, events)
	check(state == original and events.size() == 1 and data == fixture(), "resolver pure")
	check(Element.resolve(data, result.state).events.is_empty(), "idempotent")
	result.events[0].payload.x = 2
	check(events[0].payload.x == 1, "events deeply copied")
	for offset: Vector3i in Element.FACES:
		state = Rules.build_initial_state(data)
		state.boxes.water = Vector3i(4, 2, 0) + offset
		check(Element.resolve(data, state).events.size() == 1, "six face " + str(offset))
	for offset: Vector3i in [Vector3i(1, 1, 0), Vector3i(0, 0, 2), Vector3i(1, 0, 1)]:
		state.boxes.water = Vector3i(4, 2, 0) + offset
		check(Element.resolve(data, state).events.is_empty(), "no diagonal or cross floor " + str(offset))
	var disabled: Dictionary = data.duplicate(true)
	disabled.required_features.pop_back()
	state.boxes.water = Vector3i(3, 2, 0)
	check(Element.resolve(disabled, state).state == state, "legacy isolation")
	data.maps[0].voxels.append({"position": [5, 2, 0], "kind": "lava"})
	check(Element.resolve(data, state).events.size() == 1, "no propagation")
	# 下落后接触：第二次反应冷却脚下，源箱存活。
	data = fixture()
	data.boxes[0].position = [4, 2, 2]
	session.configure(data)
	result = session.perform({"type": "move", "direction": "D"})
	check(result.accepted and not session.state.failed and session.state.boxes.water == Vector3i(4, 2, 1), "post gravity cools under water box")
	data.boxes[0].element = "none"
	session.configure(data)
	before = Rules.fingerprint(session.state)
	result = session.perform({"type": "move", "direction": "D"})
	check(result.accepted and session.state.failed and result.events.back().reason == "lava_contact", "ordinary box lava landing fails")
	check(session.undo() and Rules.fingerprint(session.state) == before, "hazard failure undo")
	data = fixture()
	data.actors[0].position = [3, 2, 0]
	data.boxes[0].element = "none"
	session.configure(data)
	check(not session.perform({"type": "move", "direction": "R"}).accepted, "solid lava blocks walk")
	check(session.perform({"type": "climb", "direction": "R"}).state.failed, "lava top dangerous to actor")
	# 反应及事件不随实体/体素输入顺序变化；同格多源只选最小ID。
	data = fixture()
	data.boxes.append({"id": "aaa", "map_id": "main", "position": [4, 1, 0], "element": "water"})
	state = Rules.build_initial_state(data)
	state.boxes.water = Vector3i(3, 2, 0)
	result = Element.resolve(data, state)
	data.boxes.reverse()
	data.maps[0].voxels.reverse()
	check(result == Element.resolve(data, state) and result.events.size() == 1 and result.events[0].source_id == "aaa", "stable source ID dedup")
	print("WATER_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WATER FAIL: " + label)
