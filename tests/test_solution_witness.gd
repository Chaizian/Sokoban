extends SceneTree
const Witness = preload("res://scripts/editor/solution_witness.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Spring = preload("res://tests/test_spring_rules.gd")
const Ice = preload("res://tests/test_ice_rules.gd")
const Portal = preload("res://tests/test_portal_rules.gd")
var checks: int = 0
var failures: int = 0
const MOVE: Dictionary = {"type": "move", "direction": "R"}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var data: Dictionary = fixture()
	var sequence: Array = [MOVE.duplicate()]
	var before: String = Codec.canonical(data)
	var worker := Witness.new()
	var created: Dictionary = await worker.create(data, sequence)
	check(created.status == "verified" and created.reason == "", "classic one-push witness")
	if created.status != "verified":
		printerr(created)
		quit(1)
		return
	var proof: Dictionary = created.witness
	var state: Dictionary = Rules.apply_command(data, Rules.build_initial_state(data), MOVE).state
	check(proof.level_hash == Codec.content_hash(data) and proof.final_state_hash == Rules.fingerprint(state), "public hashes")
	check((await worker.verify(data, proof)).status == "verified", "verify known witness")
	check((await worker.verify(data, JSON.parse_string(JSON.stringify(proof)))).status == "verified", "JSON exchange")
	check(Codec.canonical(data) == before and sequence == [MOVE], "inputs unchanged")
	for field: String in ["level_hash", "final_state_hash"]:
		var forged: Dictionary = proof.duplicate(true)
		forged[field] = "0".repeat(64)
		check((await worker.verify(data, forged)).status == "invalid", "forged " + field)
		forged[field] = "g".repeat(64)
		check((await worker.verify(data, forged)).status == "invalid", "malformed " + field)
	for bad: Variant in [null, [], {}, {"type": "move"}, {"type": "move", "direction": "N"}, {"type": "move", "direction": 1}, {"type": 1, "direction": "R"}, {"type": "undo", "direction": "R"}, {"type": "move", "direction": "R", "extra": true}]:
		check((await worker.create(data, [bad])).status == "invalid", "invalid command " + str(bad))
	for key: String in proof:
		var missing: Dictionary = proof.duplicate(true)
		missing.erase(key)
		check((await worker.verify(data, missing)).status == "invalid", "missing " + key)
	for version: Variant in [true, "1", 0, 1.5]:
		var wrong: Dictionary = proof.duplicate(true)
		wrong.schema_version = version
		check((await worker.verify(data, wrong)).status == "invalid", "version type/value")
	var extra: Dictionary = proof.duplicate(true)
	extra.extra = true
	check((await worker.verify(data, extra)).status == "invalid", "extra key")
	extra = proof.duplicate(true)
	extra.rules_version = 3
	check((await worker.verify(data, extra)).status == "invalid", "rules version")
	check((await worker.create(data, [])).status == "invalid", "empty")
	check((await worker.create(data, [MOVE, MOVE])).status == "invalid", "early completion trailing command")
	check((await worker.create(data, [{"type": "move", "direction": "L"}])).status == "invalid", "unfinished")
	var blocked: Dictionary = fixture()
	blocked.maps[0].voxels.append({"position": [2, 2, 0], "kind": "wall"})
	check((await worker.create(blocked, [MOVE])).status == "invalid", "rejected movement")
	var changed: Dictionary = data.duplicate(true)
	changed.boxes[0].weight = 2
	check((await worker.verify(changed, proof)).status == "invalid", "parameter change invalidates")
	changed = data.duplicate(true)
	changed.title = "另一个标题"
	check((await worker.verify(changed, proof)).status == "verified", "title excluded")
	check((await worker.create(data, [MOVE], 0)).status == "unknown", "zero budget")
	check((await worker.verify(data, proof, -1)).status == "unknown", "negative budget")
	var cancelled_worker := Witness.new()
	process_frame.connect(cancelled_worker.cancel, CONNECT_ONE_SHOT)
	check((await cancelled_worker.create(data, [MOVE])).status == "unknown", "cancel during initial yield")
	check((await Witness.new().create(data, [MOVE])).status == "verified", "cancellation is instance local")
	var huge: Array = []
	huge.resize(10001)
	huge.fill(MOVE)
	check((await worker.create(data, huge)).status == "invalid", "command cap")
	# 64个步行命令后再推箱，跨越两次分帧。
	var long_commands: Array = []
	for index: int in range(32):
		long_commands.append({"type": "move", "direction": "L"})
		long_commands.append(MOVE.duplicate())
	long_commands.append(MOVE.duplicate())
	check((await worker.create(data, long_commands, 10000)).status == "verified", "multi-frame replay")
	var bomb: Dictionary = fixture()
	bomb.required_features = ["voxel_grid", "voxel_height", "voxel_collapse"]
	bomb.initial_inventory.actor_1.wall_bomb = 1
	bomb.maps[0].voxels.append({"position": [1, 1, 0], "kind": "breakable"})
	var bomb_result: Dictionary = await worker.create(bomb, [{"type": "wall_bomb", "direction": "U"}, MOVE])
	check(bomb_result.status == "verified", "wall_bomb then finish: " + bomb_result.reason)
	if bomb_result.status == "verified":
		check((await worker.verify(bomb, bomb_result.witness)).status == "verified", "wall_bomb verify")
	var climb: Dictionary = fixture()
	climb.required_features = ["voxel_grid", "voxel_height"]
	climb.maps[0].voxels.append({"position": [1, 1, 0], "kind": "stone"})
	var climbed: Dictionary = await worker.create(climb, [{"type": "climb", "direction": "U"}, {"type": "move", "direction": "D"}, MOVE])
	check(climbed.status == "verified", "climb then finish: " + climbed.reason)
	if climbed.status == "verified":
		check((await worker.verify(climb, climbed.witness)).status == "verified", "climb verify")
	var fallen: Dictionary = Ice.fixture()
	fallen.maps[0].voxels = fallen.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [1, 2, -1])
	check((await worker.create(fallen, [MOVE])).status == "invalid", "accepted command but failed state rejected")
	var timed := Witness.new()
	process_frame.connect(func() -> void: OS.delay_msec(15), CONNECT_ONE_SHOT)
	check((await timed.create(data, [MOVE], 5)).status == "unknown", "actual elapsed time includes yielded frame")
	var interrupted := Witness.new()
	process_frame.connect(func() -> void: process_frame.connect(interrupted.cancel, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)
	check((await interrupted.create(data, long_commands, 10000)).status == "unknown", "cancel after command validation yield")
	var spring: Dictionary = Spring.fixture()
	spring.goals[0].position = [5, 2, 0]
	await roundtrip(spring, {"type": "spring", "direction": "R"}, "spring")
	var ice: Dictionary = Ice.fixture()
	ice.boxes[0].position = [1, 2, 0]
	ice.goals[0].position = [4, 2, 0]
	await roundtrip(ice, MOVE, "ice")
	var portal: Dictionary = Portal.fixture()
	portal.boxes[0].position = [1, 2, 0]
	portal.features[0].position = [2, 2, 0]
	portal.goals[0].position = [4, 2, 0]
	await roundtrip(portal, MOVE, "portal")
	print("SOLUTION_WITNESS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func roundtrip(data: Dictionary, command: Dictionary, label: String) -> void:
	var result: Dictionary = await Witness.new().create(data, [command])
	check(result.status == "verified", label + " create: " + result.reason)
	if result.status == "verified":
		check((await Witness.new().verify(data, result.witness)).status == "verified", label + " verify")

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	var voxels: Array = []
	for y: int in range(6):
		for x: int in range(6): voxels.append({"position": [x, y, -1], "kind": "stone"})
	data.maps = [{"id": "main", "bounds": {"width": 6, "depth": 6, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [1, 2, 0]
	data.boxes = [{"id": "box_1", "map_id": "main", "position": [2, 2, 0], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_1", "map_id": "main", "position": [3, 2, 0], "accept_tag": "neutral"}]
	return data

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WITNESS FAIL: " + label)


