extends SceneTree
const Impact = preload("res://scripts/core/impact_rules.gd")
const World = preload("res://scripts/core/voxel_world.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	var state: Dictionary = initial()
	var original: Dictionary = state.duplicate(true)
	var definition_copy: Dictionary = data.duplicate(true)
	var cells: Array[Vector3i] = [Vector3i(3, 1, 0), Vector3i(2, 1, 0), Vector3i(2, 1, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, -1)]
	var result: Dictionary = Impact.break_cells(data, state, "main", cells)
	check(result.broken and result.events.size() == 2, "deduplicated real breakables only")
	check(result.events[0] == {"type": "voxel_destroyed", "map_id": "main", "position": Vector3i(2, 1, 0), "kind": "breakable", "source": "impact"}, "deterministic event contract")
	var expected: Dictionary = state.duplicate(true)
	expected.cell_overrides.main[Vector3i(2, 1, 0)] = "air"
	expected.cell_overrides.main[Vector3i(3, 1, 0)] = "air"
	check(result.state == expected and state == original and data == definition_copy, "break only overrides, inputs unchanged")
	check(not Impact.break_cells(data, result.state, "main", cells).broken, "destroyed cells not destroyed twice")
	check(not Impact.break_cells(data, state, "missing", cells).broken, "missing map safe")
	result.state.inventory.key = 0
	check(state.inventory.key == 3, "break output deeply isolated")
	result = Impact.flight(data, state, ["a"], Vector3i.RIGHT, 3)
	check(result.accepted and result.state.boxes.a == Vector3i(4, 1, 0), "single cargo crosses multiple breakables")
	check(result.events.size() == 3 and result.events.back().path == [Vector3i(2, 1, 0), Vector3i(3, 1, 0), Vector3i(4, 1, 0)], "per step destruction and full flight path")
	check(result.events[0].type == "voxel_destroyed" and result.events[1].type == "voxel_destroyed" and result.events[2].type == "box_launched", "launch follows destruction")
	expected.boxes.a = Vector3i(4, 1, 0)
	check(result.state == expected and state == original and data == definition_copy, "flight changes only cargo and overrides")
	check(World.new(data, result.state).cell_at("main", Vector3i(2, 1, 0)) == "air", "world observes override")
	for kind: String in ["wall", "stone"]:
		var blocked: Dictionary = data.duplicate(true)
		blocked.maps[0].voxels.append({"position": [4, 1, 0], "kind": kind})
		reject(blocked, state, ["a"], 3, "late fixed obstacle rolls back " + kind)
		var fixed_cells: Array[Vector3i] = [Vector3i(4, 1, 0)]
		check(not Impact.break_cells(blocked, state, "main", fixed_cells).broken, "fixed terrain cannot break " + kind)
	var disabled: Dictionary = data.duplicate(true)
	disabled.required_features.erase("impact_breaking")
	check(not Impact.break_cells(disabled, state, "main", cells).broken, "missing impact cap disables breaking")
	reject(disabled, state, ["a"], 3, "missing cap blocks flight into breakable")
	disabled.maps[0].voxels = []
	check(Impact.flight(disabled, state, ["a"], Vector3i.RIGHT, 3).accepted, "missing cap still permits clear flight")
	for category: String in ["actors", "boxes", "rocks"]:
		for position: Vector3i in [Vector3i(1, 1, 1), Vector3i(4, 1, 0)]:
			var occupied: Dictionary = state.duplicate(true)
			var occupied_def: Dictionary = data.duplicate(true)
			occupied[category]["external"] = position
			occupied_def[category].append({"id": "external", "map_id": "main"})
			reject(occupied_def, occupied, ["a"], 3, category + " load/path blocker " + str(position))
	var grouped: Dictionary = data.duplicate(true)
	grouped.boxes.append({"id": "b", "map_id": "main"})
	var group_state: Dictionary = state.duplicate(true)
	group_state.boxes.b = Vector3i(1, 1, 1)
	grouped.maps[0].voxels.append({"position": [2, 1, 1], "kind": "breakable"})
	result = Impact.flight(grouped, group_state, ["b", "a"], Vector3i.RIGHT, 3)
	check(result.accepted and result.events.size() == 5 and result.state.boxes.b == Vector3i(4, 1, 1), "stacked whole group breaks in batches")
	check(result.events[0].position == Vector3i(2, 1, 0) and result.events[1].position == Vector3i(2, 1, 1), "same step sorted impacts")
	check(result.events[-2].id == "a" and result.events[-1].id == "b" and result.events[-1].path.size() == 3, "stable member events and individual paths")
	grouped.maps[0].voxels.append({"position": [4, 1, 1], "kind": "wall"})
	reject(grouped, group_state, ["a", "b"], 3, "one member late blocker rolls back entire group")
	grouped.maps[0].voxels = []
	group_state.boxes.b = Vector3i(2, 1, 0)
	result = Impact.flight(grouped, group_state, ["a", "b"], Vector3i.RIGHT, 3)
	check(result.accepted and result.state.boxes.b == Vector3i(5, 1, 0), "ignore own swept occupancy")
	grouped.boxes[1].map_id = "other"
	reject(grouped, group_state, ["a", "b"], 1, "cross map members rejected")
	var long_range: Dictionary = fixture()
	long_range.maps[0].bounds.width = 16
	long_range.maps[0].voxels = []
	result = Impact.flight(long_range, state, ["a"], Vector3i.RIGHT, 12)
	check(result.accepted and result.events.back().path.size() == 12 and result.state.boxes.a == Vector3i(13, 1, 0), "maximum range twelve, no support or gravity required")
	reject(data, state, ["missing"], 1, "missing member")
	reject(data, state, ["a", "a"], 1, "duplicate member")
	reject(data, state, [], 1, "empty members")
	for distance: int in [0, 13, 8]: reject(data, state, ["a"], distance, "invalid range or bounds " + str(distance))
	check(not Impact.flight(data, state, ["a"], Vector3i(1, 1, 0), 1).accepted, "diagonal rejected")
	check(not Impact.flight(data, state, ["a"], Vector3i(0, 0, 1), 1).accepted, "vertical launch rejected")
	for heading: Vector3i in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i(0, 1, 0), Vector3i(0, -1, 0)]:
		var clear: Dictionary = fixture()
		clear.maps[0].voxels = []
		check(Impact.flight(clear, state, ["a"], heading, 1).accepted, "four headings accepted " + str(heading))
	print("IMPACT_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func reject(data: Dictionary, state: Dictionary, members: Array, distance: int, label: String) -> void:
	var before: Dictionary = state.duplicate(true)
	var result: Dictionary = Impact.flight(data, state, members, Vector3i.RIGHT, distance)
	check(not result.accepted and not result.reason.is_empty() and result.events.is_empty() and result.state == before and state == before, label)

static func fixture() -> Dictionary:
	return {"required_features": ["voxel_grid", "voxel_height", "voxel_collapse", "impact_breaking"], "root_map_id": "main", "actors": [], "boxes": [{"id": "a", "map_id": "main"}], "rocks": [], "maps": [{"id": "main", "bounds": {"width": 8, "depth": 4, "min_h": -1, "height": 5}, "voxels": [{"position": [2, 1, 0], "kind": "breakable"}, {"position": [3, 1, 0], "kind": "breakable"}, {"position": [0, 0, -1], "kind": "stone"}]}]}

static func initial() -> Dictionary:
	return {"actors": {}, "boxes": {"a": Vector3i(1, 1, 0)}, "rocks": {}, "cell_overrides": {"main": {}}, "inventory": {"key": 3}, "action_count": 7, "move_count": 2, "push_count": 1, "won": false}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("IMPACT FAIL: " + label)
