extends SceneTree
const Fixture = preload("res://tests/test_fire_rules.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = Fixture.fixture()
	check(Loader.validate(data).ok, "height fire without collapse valid")
	check(Rules.build_initial_state(data).cell_overrides.main.is_empty(), "initial no cooling")
	for value: Variant in ["ice", "Fire", 1, null, {}, []]:
		var bad: Dictionary = data.duplicate(true)
		bad.boxes[0].element = value
		check(not Loader.validate(bad).ok, "invalid element " + str(value))
	for features: Array in [["voxel_grid", "fire_elements"], ["voxel_grid", "fire_elements", "voxel_height"], ["voxel_grid", "voxel_height", "fire_elements", "fire_elements"], ["voxel_grid", "voxel_height", "fire_elements", "impact_breaking"]]:
		var bad: Dictionary = data.duplicate(true)
		bad.required_features = features
		check(not Loader.validate(bad).ok, "exact feature suffix " + str(features))
	var bad: Dictionary = data.duplicate(true)
	bad.required_features.pop_back()
	check(not Loader.validate(bad).ok, "old capability forbids element and frost")
	bad.boxes[0].erase("element")
	check(not Loader.validate(bad).ok, "old capability forbids frost alone")
	bad.maps[0].voxels.pop_back()
	check(Loader.validate(bad).ok, "old height valid")
	print("LEGACY_FIRE_TEST_HASH: " + Rules.Codec.content_hash(bad))
	bad = data.duplicate(true)
	bad.boxes[0].element = "none"
	check(Loader.validate(bad).ok and Rules.Codec.content_hash(bad) != Rules.Codec.content_hash(data), "element affects hash")
	bad.boxes[0].erase("element")
	check(Loader.validate(bad).ok, "element optional")
	bad = data.duplicate(true)
	bad.required_features.pop_back()
	bad.maps[0].voxels.pop_back()
	bad.boxes[0].element = "none"
	check(not Loader.validate(bad).ok, "explicit none without cap rejected")
	bad = data.duplicate(true)
	bad.required_features.insert(2, "water_elements")
	check(Loader.validate(bad).ok, "water fire ordered suffix accepted")
	bad.required_features = ["voxel_grid", "voxel_height", "fire_elements", "water_elements"]
	check(not Loader.validate(bad).ok, "fire must be last")
	bad = data.duplicate(true)
	bad.actors[0].position = [4, 2, 0]
	check(not Loader.validate(bad).ok, "frost solid occupancy rejected")
	bad = data.duplicate(true)
	for i: int in range(12):
		var box: Dictionary = bad.boxes[0].duplicate(true)
		box.id = "extra_%d" % i
		bad.boxes.append(box)
	check(not Loader.validate(bad).ok, "fire box capacity enforced")
	data.goals[0].position = [3, 2, 0]
	var solved: Dictionary = await Solver.new().solve(data, 100, 2000)
	check(solved.status == "solved", "solver supports fire")
	var state: Dictionary = Rules.build_initial_state(data)
	for command: Dictionary in solved.commands: state = Rules.apply_command(data, state, command).state
	check(state.completed and not state.failed and not state.cell_overrides.main.is_empty(), "solver witness public replay")
	print("FIRE_DATA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIRE DATA FAIL: " + label)
