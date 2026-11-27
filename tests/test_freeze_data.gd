extends SceneTree
const Fixture = preload("res://tests/test_freeze_rules.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func _initialize() -> void:
	var data: Dictionary = Fixture.fixture()
	data.required_features = ["voxel_grid", "voxel_height", "ice_elements"]
	data.boxes[0].element = "ice"
	data.maps[0].voxels.back().kind = "pond"
	check(Loader.validate(data).ok, "valid ice")
	for variant: int in range(5):
		var bad: Dictionary = data.duplicate(true)
		match variant:
			0: bad.required_features.erase("ice_elements")
			1: bad.required_features.erase("voxel_height")
			2: bad.required_features.append("fire_elements")
			3: bad.required_features.append("ice_elements")
			4: bad.maps[0].voxels.back().position = [2, 2, -1]
		check(not Loader.validate(bad).ok, "strict invalid %d" % variant)
	data.goals[0].position = [3, 2, 0]
	var solved: Dictionary = await Solver.new().solve(data, 100, 2000)
	check(solved.status == "solved", "ice solver")
	var state: Dictionary = Rules.build_initial_state(data)
	for command: Dictionary in solved.commands: state = Rules.apply_command(data, state, command).state
	check(state.completed and not state.failed and state.cell_overrides.main[Vector3i(4, 2, 0)] == "glacier", "public witness")
	data = Fixture.fixture()
	data.required_features = ["voxel_grid", "voxel_height", "ice_elements"]
	data.boxes[0].element = "ice"
	data.maps[0].voxels.pop_back()
	for voxel: Dictionary in data.maps[0].voxels:
		if voxel.position == [2, 2, -1]: voxel.kind = "pond"
	check(not Loader.validate(data).ok, "initial pond danger")
	print("FREEZE_DATA: 9 checks, %d failures" % failures)
	quit(1 if failures else 0)
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr(label)
