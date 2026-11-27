extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const World = preload("res://scripts/core/voxel_world.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "collapse capability and breakable support accepted")
	var session := Session.new()
	session.configure(data)
	var initial: String = Rules.fingerprint(session.state)
	var result: Dictionary = session.perform({"type": "wall_bomb", "direction": "R"})
	check(result.accepted, "bomb accepted")
	if result.accepted:
		check(session.state.boxes.box_1 == Vector3i(2, 2, 0), "crate settles after support removal")
		check(session.state.action_count == 1 and session.state.item_use_count == 1 and session.state.move_count == 0, "item counts without moving")
		check(session.state.inventory.actor_1.wall_bomb == 1, "one bomb consumed")
		var world := World.new(data, session.state)
		check(world.cell_at("main", Vector3i(2, 2, 0)) == "air" and world.cell_at("main", Vector3i(3, 2, 0)) == "air", "radius one removes multiple supports")
		check(world.cell_at("main", Vector3i(2, 1, 0)) == "wall" and world.cell_at("main", Vector3i(2, 3, 0)) == "stone", "fixed terrain survives blast and does not fall")
		check(world.cell_at("main", Vector3i(4, 2, 0)) == "breakable", "no chain reaction beyond radius")
		check(session.state.actors.actor_1 == Vector3i(1, 2, 0), "blast does not hurt or displace actor")
		check(session.undo() and Rules.fingerprint(session.state) == initial, "undo restores terrain inventory and counters")
	for command: Dictionary in [{"type": "wall_bomb", "direction": "L"}, {"type": "wall_bomb", "direction": "N"}, {"type": "power", "direction": "R"}, {"type": "wall_bomb", "direction": "R", "extra": true}]:
		check(not session.perform(command).accepted and Rules.fingerprint(session.state) == initial and session.history.is_empty(), "invalid bomb immutable: " + str(command))
	var empty: Dictionary = data.duplicate(true)
	empty.initial_inventory.actor_1.wall_bomb = 0
	session.configure(empty)
	var before: String = Rules.fingerprint(session.state)
	check(not session.perform({"type": "wall_bomb", "direction": "R"}).accepted and Rules.fingerprint(session.state) == before, "no bombs immutable")
	for features: Array in [["voxel_grid"], ["voxel_grid", "voxel_height"]]:
		var old: Dictionary = data.duplicate(true)
		old.required_features = features
		check(not Loader.validate(old).ok, "breakable requires collapse capability")
		session.configure(old)
		check(not session.state.has("inventory") and not session.perform({"type": "wall_bomb", "direction": "R"}).accepted, "old capabilities have no new state and reject bomb")
		var canonical: Dictionary = old.duplicate(true)
		for key: String in ["id", "revision", "title", "metadata", "generation", "witness"]:
			canonical.erase(key)
		canonical.voxel_rules = Codec.VOXEL_RULES
		if old.required_features.has("voxel_height"):
			canonical.actor_surface_rules = {"wall_top_walkable": false, "wall_climbable": false, "revision": 1}
		check(Codec.content_hash(old) == Codec.canonical(canonical).sha256_text(), "capability-specific hash includes wall-top safety rule")
	for count: int in [-1, 10]:
		var invalid: Dictionary = data.duplicate(true)
		invalid.initial_inventory.actor_1.wall_bomb = count
		check(not Loader.validate(invalid).ok, "inventory bounded")
	var maximum: Dictionary = data.duplicate(true)
	maximum.initial_inventory.actor_1.wall_bomb = 9
	check(Loader.validate(maximum).ok, "nine bombs allowed")
	maximum.initial_inventory.actor_1.power_charge = 1
	check(not Loader.validate(maximum).ok, "power still forbidden")
	for pos: Array in [[0, 2, 0], [5, 2, 0], [2, 0, 0], [2, 5, 0]]:
		var boundary: Dictionary = data.duplicate(true)
		boundary.maps[0].voxels.append({"position": pos, "kind": "breakable"})
		check(not Loader.validate(boundary).ok, "boundary breakable rejected")
	var pit: Dictionary = data.duplicate(true)
	pit.maps[0].voxels = pit.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [2, 2, -1])
	session.configure(pit)
	before = Rules.fingerprint(session.state)
	result = session.perform({"type": "wall_bomb", "direction": "R"})
	check(result.accepted and session.state.failed and not session.state.completed, "collapse out of map fails")
	check(session.undo() and Rules.fingerprint(session.state) == before, "fatal collapse undo exact")
	# 已有公共重力对砸人的判定；爆炸自身没有伤害。
	session.configure(data)
	session.state.boxes.box_1 = Vector3i(1, 2, 2)
	before = Rules.fingerprint(session.state)
	result = session.perform({"type": "wall_bomb", "direction": "R"})
	check(result.accepted and session.state.failed and result.events.any(func(e: Dictionary) -> bool: return e.get("reason") == "crushed"), "settling crate crushes actor")
	check(session.undo() and Rules.fingerprint(session.state) == before, "crush undo exact")
	print("COLLAPSE_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.id = "collapse_test"
	data.required_features = ["voxel_grid", "voxel_height", "voxel_collapse"]
	var voxels: Array = []
	for y: int in range(6):
		for x: int in range(6):
			voxels.append({"position": [x, y, -1], "kind": "stone"})
	for pos: Array in [[2, 2, 0], [3, 2, 0], [4, 2, 0]]:
		voxels.append({"position": pos, "kind": "breakable"})
	voxels.append({"position": [2, 1, 0], "kind": "wall"})
	voxels.append({"position": [2, 3, 0], "kind": "stone"})
	data.maps = [{"id": "main", "bounds": {"width": 6, "depth": 6, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [1, 2, 0]
	data.boxes = [{"id": "box_1", "map_id": "main", "position": [2, 2, 1], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_1", "map_id": "main", "position": [4, 4, 0], "accept_tag": "neutral"}]
	data.initial_inventory.actor_1.wall_bomb = 2
	return data

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("COLLAPSE FAIL: " + message)
