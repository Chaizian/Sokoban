extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Height = preload("res://tests/test_height_rules.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	var data: Dictionary = Height.fixture()
	# 同高台地上，一格箱顶与两格墙顶构成此前可连续攀上的阶梯。
	data.actors[0].position = [0, 3, 0]
	data.maps[0].voxels.append({"position": [2, 3, 0], "kind": "wall"})
	data.maps[0].voxels.append({"position": [2, 3, 1], "kind": "wall"})
	check(Loader.validate(data).ok, "fixture loads")
	var state: Dictionary = Rules.build_initial_state(data)
	var result: Dictionary = Rules.apply_command(data, state, {"type": "climb", "direction": "R"})
	check(result.accepted and result.state.actors.actor_1 == Vector3i(1, 3, 1), "crate top still climbable")
	state = result.state
	var before: String = Rules.fingerprint(state)
	result = Rules.apply_command(data, state, {"type": "climb", "direction": "R"})
	check(not result.accepted and result.reason == "unclimbable_wall" and Rules.fingerprint(state) == before, "cannot climb from crate onto hidden wall")
	var boxes: Dictionary = state.boxes.duplicate(true)
	for attempt: int in range(10):
		result = Rules.apply_command(data, state, {"type": "climb", "direction": "R"})
	check(state.actors.actor_1 == Vector3i(1, 3, 1) and state.boxes == boxes, "holding climb cannot levitate actor or crate")
	# 相同几何形状的stone台地可以登顶，不能一刀切封掉高度玩法。
	for voxel: Dictionary in data.maps[0].voxels:
		if voxel.position[0] == 2 and voxel.position[1] == 3: voxel.kind = "stone"
	result = Rules.apply_command(data, state, {"type": "climb", "direction": "R"})
	check(result.accepted and result.state.actors.actor_1 == Vector3i(2, 3, 2), "stone terrace remains climbable")
	var tall: Dictionary = result.state
	data.maps[0].voxels.append({"position": [3, 3, 1], "kind": "wall"})
	result = Rules.apply_command(data, tall, {"type": "move", "direction": "R"})
	check(not result.accepted and result.reason == "unclimbable_wall", "horizontal entry cannot bypass wall-top ban")
	data.actors[0].position = [3, 3, 2]
	check(not Loader.validate(data).ok, "actor cannot spawn atop wall")
	print("WALL_CLIMB: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WALL CLIMB FAIL: " + message)
