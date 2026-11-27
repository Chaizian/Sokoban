extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	var loaded: Dictionary = Loader.load_file("res://data/levels/c1_01.json")
	check(loaded.ok and loaded.definition.get("schema_version") == 3, "schema2 is imported into one schema3 runtime")
	if not loaded.ok or loaded.definition.get("schema_version") != 3:
		finish()
		return
	var definition: Dictionary = loaded.definition
	var state: Dictionary = Rules.build_initial_state(definition)
	check(state.actors.actor_1 is Vector3i, "three-dimensional runtime")
	check(Space.world_center(Vector3i(2, 3, 4)) == Vector3(2.5, 4.5, 3.5), "logical height maps to world Y")
	var world := World.new(definition, state)
	check(world.cell_at("main", Vector3i(2, 3, -1)) == "stone", "explicit floor below actor")
	check(world.has_support("main", Vector3i(2, 3, 0)), "ground support")
	check(not world.has_support("main", Vector3i(2, 3, 2)), "air is not floor")
	check(world.cell_at("main", Vector3i(0, 0, 1)) == "wall", "wall volume has height")
	var changed: Dictionary = state.duplicate(true)
	changed.cell_overrides.main[Vector3i(2, 2, -1)] = "air"
	var before: String = Rules.fingerprint(changed)
	check(not Rules.apply_command(definition, changed, {"type": "move", "direction": "U"}).accepted, "unsupported ledge cannot be walked over in chapter one")
	check(Rules.fingerprint(changed) == before, "rejected move leaves override unchanged")
	check(World.new(definition, state).has_support("main", Vector3i(2, 2, 0)), "snapshot and definition not polluted")
	check(Rules.fingerprint(changed) != Rules.fingerprint(state), "terrain changes affect hash")
	var raised: Dictionary = state.duplicate(true)
	raised.boxes.box_1 += Space.UP_HEIGHT
	check(World.new(definition, raised).box_at("main", state.boxes.box_1).is_empty(), "same projection different height is different occupancy")
	check(Rules.fingerprint(raised) != Rules.fingerprint(state), "height affects hash")
	var reordered: Dictionary = definition.duplicate(true)
	reordered.maps[0].voxels.reverse()
	check(Codec.content_hash(reordered) == Codec.content_hash(definition), "voxel author order does not alter content identity")
	var commands_a: Array = [{"type": "move", "direction": "U"}, {"type": "move", "direction": "R"}]
	var commands_b: Array = commands_a.duplicate(true)
	commands_b.reverse()
	check(Codec.canonical(commands_a) != Codec.canonical(commands_b), "command order remains meaningful")
	for problem: String in ["fraction", "duplicate_voxel", "unsupported_kind", "unsupported_feature", "no_support", "overlap", "bounds"]:
		var bad: Dictionary = definition.duplicate(true)
		match problem:
			"fraction": bad.actors[0].position[2] = 0.5
			"duplicate_voxel": bad.maps[0].voxels.append(bad.maps[0].voxels[0].duplicate(true))
			"unsupported_kind": bad.maps[0].voxels[0].kind = "spring"
			"unsupported_feature": bad.required_features.append("gravity")
			"no_support": bad.actors[0].position = [2, 3, 4]
			"overlap": bad.actors[0].position = bad.boxes[0].position.duplicate()
			"bounds": bad.maps[0].bounds.height = 100
		check(not Loader.validate(bad).ok, "reject invalid " + problem)
	finish()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("VOXEL FAIL: " + message)

func finish() -> void:
	print("VOXEL_CORE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
