extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "supported high box fixture validates")
	var session := Session.new()
	session.configure(data)
	var initial: String = Rules.fingerprint(session.state)
	var result: Dictionary = session.perform({"type": "wall_bomb", "direction": "R"})
	check(result.accepted and not session.state.failed and session.state.boxes.box_1 == Vector3i(3, 2, 0), "falling box smashes lower support and continues")
	check(session.state.cell_overrides.main.get(Vector3i(3, 2, 0)) == "air" and session.state.cell_overrides.main.get(Vector3i(3, 2, 2)) == "air", "bomb and fall break different levels")
	check(result.events.any(func(e: Dictionary) -> bool: return e.type == "voxel_destroyed" and e.get("source") == "impact_fall"), "fall destruction event identifies impact")
	check(session.state.action_count == 1 and session.state.item_use_count == 1 and session.state.inventory.actor_1.wall_bomb == 0, "chain costs only original command resource")
	check(session.undo() and Rules.fingerprint(session.state) == initial, "undo restores both floors cargo and inventory")
	var old: Dictionary = fixture()
	old.required_features.erase("impact_breaking")
	result = Rules.apply_command(old, Rules.build_initial_state(old), {"type": "wall_bomb", "direction": "R"})
	check(result.accepted and result.state.boxes.box_1.z == 1 and not result.state.cell_overrides.main.has(Vector3i(3, 2, 0)), "legacy collapse retains non-impact behavior")
	var rock: Dictionary = fixture()
	rock.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "impact_breaking"]
	rock.rocks = [{"id": "rock_1", "map_id": "main", "position": [3, 2, 3]}]
	rock.boxes[0].position = [6, 5, 0]
	check(Loader.validate(rock).ok, "falling rock fixture validates")
	result = Rules.apply_command(rock, Rules.build_initial_state(rock), {"type": "wall_bomb", "direction": "R"})
	check(result.accepted and not result.state.failed and result.state.rocks.rock_1.z == 0, "falling rock smashes support")
	var actor: Dictionary = fixture()
	actor.boxes[0].position = [6, 5, 0]
	var state: Dictionary = Rules.apply_command(actor, Rules.build_initial_state(actor), {"type": "wall_bomb", "direction": "R"}).state
	result = Rules.apply_command(actor, state, {"type": "move", "direction": "R"})
	check(result.accepted and result.state.actors.actor_1.z == 1 and not result.state.cell_overrides.main.has(Vector3i(3, 2, 0)), "falling actor does not smash breakable floor")
	state = Rules.build_initial_state(data)
	result = Rules.apply_command(data, state, {"type": "move", "direction": "U"})
	check(not result.state.cell_overrides.main.has(Vector3i(3, 2, 0)), "stationary supported box never destroys floor merely by weight")
	var rigid: Dictionary = fixture()
	rigid.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "glue_boxes", "impact_breaking"]
	rigid.maps[0].voxels.append_array([{"position": [3, 3, 2], "kind": "breakable"}, {"position": [3, 3, 0], "kind": "breakable"}, {"position": [3, 1, 3], "kind": "wall"}, {"position": [2, 1, 2], "kind": "stone"}])
	rigid.boxes.append({"id": "box_2", "map_id": "main", "position": [3, 3, 3], "tag": "neutral", "weight": 1, "handles": []})
	rigid.goals.append({"id": "goal_2", "map_id": "main", "position": [7, 4, 0], "accept_tag": "neutral"})
	rigid.features = [{"id": "glue", "kind": "glue", "map_id": "main", "position": [3, 1, 3], "direction": "D", "mode": "bond"}]
	rigid.actors[0].position = [2, 1, 3]
	check(Loader.validate(rigid).ok, "rigid fall fixture validates")
	session.configure(rigid)
	check(session.perform({"type": "glue", "direction": "R"}).accepted and session.perform({"type": "move", "direction": "D"}).accepted, "connect raised group and approach support")
	initial = Rules.fingerprint(session.state)
	result = session.perform({"type": "wall_bomb", "direction": "R"})
	check(result.accepted and not session.state.failed and session.state.boxes.box_1.z == 0 and session.state.boxes.box_2.z == 0 and session.state.glue_groups.size() == 1, "rigid group smashes both lower contacts and falls without splitting")
	check(session.undo() and Rules.fingerprint(session.state) == initial, "rigid impact undo restores all supports group and bomb")
	print("IMPACT_FALLS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.id = "impact_fall_test"
	data.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "impact_breaking"]
	var voxels: Array = []
	for y: int in range(7):
		for x: int in range(9): voxels.append({"position": [x, y, -1], "kind": "stone"})
	for spec: Array in [[[2, 2, 1], "stone"], [[3, 2, 2], "breakable"], [[3, 2, 0], "breakable"]]: voxels.append({"position": spec[0], "kind": spec[1]})
	data.maps = [{"id": "main", "bounds": {"width": 9, "depth": 7, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [2, 2, 2]
	data.boxes = [{"id": "box_1", "map_id": "main", "position": [3, 2, 3], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_1", "map_id": "main", "position": [7, 5, 0], "accept_tag": "neutral"}]
	data.initial_inventory.actor_1.wall_bomb = 1
	return data

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("IMPACT FALL FAIL: " + message)
