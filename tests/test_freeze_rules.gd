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
	voxels.append({"position": [4, 2, 0], "kind": "frost"})
	return {"schema_version": 3, "ruleset": "sokoban", "rules_version": 2, "id": "fire_test", "revision": 1, "title": "Fire", "required_features": ["voxel_grid", "voxel_height", "fire_elements"], "root_map_id": "main", "maps": [{"id": "main", "bounds": {"width": 7, "depth": 6, "min_h": -1, "height": 6}, "voxels": voxels}], "actors": [{"id": "actor", "map_id": "main", "position": [1, 2, 0], "base_strength": 1, "abilities": []}], "active_actor_id": "actor", "boxes": [{"id": "fire", "map_id": "main", "position": [2, 2, 0], "tag": "neutral", "weight": 1, "handles": [], "element": "fire"}], "goals": [{"id": "goal", "map_id": "main", "position": [5, 2, 0], "accept_tag": "neutral"}], "features": [], "gates": [], "pickups": [], "containers": [], "initial_inventory": {"actor": {"wall_bomb": 0, "power_charge": 0}}}

func _initialize() -> void:
	var data: Dictionary = fixture()
	data.required_features = ["voxel_grid", "voxel_height", "ice_elements"]
	data.boxes[0].element = "ice"
	data.maps[0].voxels.back().kind = "pond"
	var session := Session.new()
	session.configure(data)
	var before: String = Rules.fingerprint(session.state)
	check(session.state.cell_overrides.main.is_empty(), "initial inert")
	var result: Dictionary = session.perform({"type": "move", "direction": "R"})
	check(result.accepted and session.state.cell_overrides.main[Vector3i(4, 2, 0)] == "glacier", "freeze six face")
	check(session.state.boxes.fire == Vector3i(3, 2, 0), "source retained")
	check(Element.resolve(data, session.state).events.is_empty(), "idempotent")
	check(session.undo() and Rules.fingerprint(session.state) == before, "full undo")
	check(not session.perform({"type": "invalid", "direction": "R"}).accepted and Rules.fingerprint(session.state) == before, "reject atomic")
	for kind: String in ["frost", "pond", "glacier"]:
		data.required_features = ["voxel_grid", "voxel_height", "fire_elements", "ice_elements"]
		data.maps[0].voxels.back().kind = kind
		data.boxes = [data.boxes[0]]
		data.boxes.append({"id": "hot", "map_id": "main", "position": [4, 1, 0], "element": "fire"})
		var state: Dictionary = Rules.build_initial_state(data)
		state.boxes.fire = Vector3i(3, 2, 0)
		result = Element.resolve(data, state)
		check(result.state == state and result.events.size() == 1 and result.events[0].type == "element_conflict", "conflict " + kind)
		data.boxes.reverse()
		check(result == Element.resolve(data, state), "order independent")
		data.boxes.reverse()
	data = fixture()
	data.required_features = ["voxel_grid", "voxel_height", "ice_elements"]
	data.boxes[0].element = "ice"
	data.maps[0].voxels.pop_back()
	for voxel: Dictionary in data.maps[0].voxels:
		if voxel.position in [[2, 2, -1], [3, 2, -1]]: voxel.kind = "glacier"
	data.boxes[0].position = [5, 4, 0]
	session.configure(data)
	result = session.perform({"type": "move", "direction": "R"})
	check(result.accepted and session.state.actors.actor == Vector3i(4, 2, 0), "glacier slides without ice_floors")
	# 火融脚下冰面，危险失败仍是可完整撤销的已接受事务。
	data.required_features.insert(2, "fire_elements")
	data.boxes[0].element = "fire"
	data.boxes[0].position = [3, 1, -1]
	session.configure(data)
	before = Rules.fingerprint(session.state)
	result = session.perform({"type": "move", "direction": "D"})
	check(result.accepted and session.state.failed and session.state.cell_overrides.main[Vector3i(3, 2, -1)] == "pond", "remelt dangerous top")
	check(session.undo() and Rules.fingerprint(session.state) == before, "danger undo")
	print("FREEZE_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FREEZE FAIL: " + label)
