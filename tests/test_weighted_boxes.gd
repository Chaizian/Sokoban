extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Goals = preload("res://scripts/core/goal_rules.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: " + label)
func fixture(height: bool = false) -> Dictionary:
	var voxels: Array = []
	for y: int in range(5):
		for x: int in range(7):
			voxels.append({"position": [x,y,-1], "kind": "stone"})
			if x == 0 or x == 6 or y == 0 or y == 4:
				voxels.append({"position": [x,y,0], "kind": "wall"})
	return {"schema_version":3,"ruleset":"sokoban","rules_version":2,"id":"tag_test","revision":1,"title":"标签测试","required_features":(["voxel_grid","voxel_height","weighted_boxes"] if height else ["voxel_grid","weighted_boxes"]),"root_map_id":"main","maps":[{"id":"main","bounds":{"width":7,"depth":5,"min_h":-1,"height":6},"voxels":voxels}],"actors":[{"id":"player","map_id":"main","position":[1,1,0],"base_strength":1,"abilities":[]}],"active_actor_id":"player","boxes":[{"id":"a","map_id":"main","position":[2,1,0],"tag":"neutral","weight":1,"handles":[]},{"id":"b","map_id":"main","position":[3,3,0],"tag":"neutral","weight":1,"handles":[]}],"goals":[{"id":"ga","map_id":"main","position":[3,1,0],"accept_tag":"neutral"},{"id":"gb","map_id":"main","position":[3,3,0],"accept_tag":"neutral"}],"features":[],"gates":[],"pickups":[],"containers":[],"initial_inventory":{"player":{"wall_bomb":0,"power_charge":0}}}
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	for height: bool in [false, true]:
		for strength: int in [1, 2]:
			for weight: int in [1, 2]:
				var data: Dictionary = fixture(height)
				data.actors[0].base_strength = strength
				data.boxes[0].weight = weight
				check(Loader.validate(data).ok, "weighted fixture valid")
				var session: RefCounted = Session.new()
				session.configure(data)
				var before: String = Codec.fingerprint(session.state)
				var result: Dictionary = session.perform({"type":"move","direction":"R"})
				check(result.accepted == (weight <= strength), "strength/weight matrix")
				if weight > strength:
					check(result.reason == "insufficient_strength" and result.events.is_empty(), "explicit refusal")
					check(Codec.fingerprint(session.state) == before and session.history.is_empty(), "refusal full transaction unchanged")
				else:
					check(session.state.move_count == 1 and session.state.push_count == 1, "successful push counters")
					check(session.undo() and Codec.fingerprint(session.state) == before, "full undo")
	for field: String in ["weight", "base_strength"]:
		for value: Variant in [0, 3, -1, 1.5, 2.5, true, false, null, "2", [], {}]:
			var bad: Dictionary = fixture()
			if field == "weight": bad.boxes[0][field] = value
			else: bad.actors[0][field] = value
			var before: String = Codec.canonical(bad)
			check(not Loader.validate(bad).ok, "strict bad enum " + field + str(value))
			check(Codec.canonical(bad) == before, "validation atomic")
		var missing: Dictionary = fixture()
		missing.required_features = ["voxel_grid"]
		if field == "weight": missing.boxes[0][field] = 2
		else: missing.actors[0][field] = 2
		check(not Loader.validate(missing).ok, "requires weighted capability")
	for caps: Array in [["weighted_boxes", "voxel_grid"], ["voxel_grid", "weighted_boxes", "weighted_boxes"], ["voxel_grid", "weighted_boxes", "voxel_height"], ["voxel_grid", "tagged_goals", "weighted_boxes"]]:
		var bad: Dictionary = fixture()
		bad.required_features = caps
		check(not Loader.validate(bad).ok, "strict cap order / duplicate")
	for height: bool in [false, true]:
		var strong: Dictionary = fixture(height)
		strong.actors[0].base_strength = 2
		strong.boxes[0].weight = 2
		strong.boxes[1].position = [3,1,0]
		var state: Dictionary = Rules.build_initial_state(strong)
		var blocked: Dictionary = Rules.apply_command(strong, state, {"type":"move","direction":"R"})
		check(not blocked.accepted and blocked.reason == "blocked_box" and blocked.state == state, "strength does not permit chains")
		strong.boxes[1].position = [2,1,1]
		state = Rules.build_initial_state(strong)
		blocked = Rules.apply_command(strong, state, {"type":"move","direction":"R"})
		check(not blocked.accepted and blocked.reason == "loaded_box" and blocked.state == state, "strength does not permit loaded cargo")
		strong.boxes[1].position = [3,3,0]
		strong.goals[0].position = [3,1,0]
		var solved: Dictionary = await Solver.new().solve(strong, 500, 2000)
		check(solved.status == "solved", "weighted budget solver")
		if solved.status == "solved":
			var proof: Dictionary = await Witness.new().create(strong, solved.commands)
			check(proof.status == "verified", "public weighted witness")
		var limited: Dictionary = await Solver.new().solve(strong, 1, 2000)
		check(limited.status == "unknown", "weighted search budget remains unknown")
	var neutral: Dictionary = fixture()
	var old: Dictionary = neutral.duplicate(true)
	old.required_features = ["voxel_grid"]
	check(Codec.content_hash(old) != Codec.content_hash(neutral), "weighted rule semantics changes hash")
	var tagged: Dictionary = fixture()
	tagged.required_features.append("tagged_goals")
	for box: Dictionary in tagged.boxes: box.tag = "circle"; box.weight = 2
	for goal: Dictionary in tagged.goals: goal.accept_tag = "circle"
	check(Loader.validate(tagged).ok, "tag independent from weight")
	for name: String in ["water", "fire", "freeze", "magnet"]:
		var loaded: Dictionary = Loader.load_file("res://data/demos/" + name + "_demo.json")
		check(loaded.ok, "existing demo loads " + name)
		if not loaded.ok: continue
		var data: Dictionary = loaded.definition
		data.required_features.append("weighted_boxes")
		for box: Dictionary in data.boxes: box.weight = 2
		check(Loader.validate(data).ok, "material / element independent from weight " + name)
	var walking: Dictionary = fixture(true)
	walking.actors[0].base_strength = 2
	walking.boxes[0].weight = 2
	var walker: RefCounted = Session.new()
	walker.configure(walking)
	var initial: String = Codec.fingerprint(walker.state)
	var random := RandomNumberGenerator.new()
	random.seed = 111114
	var valid: int = 0
	for attempt: int in range(4000):
		var before: String = Codec.fingerprint(walker.state)
		var step: Dictionary = walker.perform({"type":"move", "direction":["U","D","L","R"][random.randi_range(0,3)]})
		if not step.accepted: continue
		valid += 1
		check(walker.undo() and Codec.fingerprint(walker.state) == before, "seed111114 full undo attempt " + str(attempt))
		if valid >= 1000: break
	check(valid == 1000 and Codec.fingerprint(walker.state) == initial, "1000 seeded weighted valid move/undo")
	var weak: Dictionary = fixture(true)
	weak.boxes[0].weight = 2
	var weak_state: Dictionary = Rules.build_initial_state(weak)
	var no_climb: Dictionary = Rules.apply_command(weak, weak_state, {"type":"move","direction":"R"})
	check(not no_climb.accepted and no_climb.state.actors.player == Vector3i(1,1,0), "weak hand push never auto climbs")
	var climb: Dictionary = Rules.apply_command(weak, weak_state, {"type":"climb","direction":"R"})
	check(climb.accepted and climb.state.actors.player == Vector3i(2,1,1), "explicit climb remains available")
	check(not weak_state.has("weight") and not weak_state.has("base_strength"), "static fields absent from runtime")
	await _demo()
	_springs()
	_surfaces()
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/verification/tagged-goals-baseline.json"))
	check(baseline.size() == 12, "twelve baseline entries")
	for id: String in baseline:
		var loaded: Dictionary = Loader.load_file((("res://tests/fixtures/chapter" + id.substr(1,2) + "_revision1/") if not id.begins_with("c01_") else "res://data/levels/") + id + ".json")
		check(loaded.ok, "old validates " + id)
		if loaded.ok:
			check(Codec.content_hash(loaded.definition) == baseline[id].content_hash, "old content identity " + id)
			check(Codec.fingerprint(Rules.build_initial_state(loaded.definition)) == baseline[id].initial_state_hash, "old initial identity " + id)
	print("WEIGHTED_BOXES checks: ", checks, " failures: ", failures)
	quit(1 if failures else 0)

func _demo() -> void:
	var loaded: Dictionary = Loader.load_file("res://data/demos/weighted_boxes_demo.json")
	check(loaded.ok, "weighted magnetic demo loads")
	if not loaded.ok: return
	var data: Dictionary = loaded.definition
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/weighted-boxes-witness.json"))
	var session: RefCounted = Session.new()
	session.configure(data)
	var hashes: Array[String] = [Codec.fingerprint(session.state)]
	var blocked: Dictionary = session.perform(plan.blocked_command)
	check(not blocked.accepted and blocked.reason == "insufficient_strength" and session.history.is_empty() and Codec.fingerprint(session.state) == hashes[0], "demo initial refusal atomic")
	for command: Dictionary in plan.commands:
		check(session.perform(command).accepted, "demo command accepted")
		hashes.append(Codec.fingerprint(session.state))
	check(session.state.completed and session.state.action_count == 3 and session.state.move_count == 2 and session.state.push_count == 0, "demo magnet bypasses hand strength with exact counters")
	while session.undo():
		hashes.pop_back()
		check(Codec.fingerprint(session.state) == hashes[-1], "demo full undo")
	var proof: Dictionary = await Witness.new().create(data, plan.commands)
	check(proof.status == "verified", "demo public witness")
	if proof.status == "verified":
		var restored: Dictionary = await Witness.new().verify(data, JSON.parse_string(JSON.stringify(proof.witness)))
		check(restored.status == "verified", "JSON witness semantic roundtrip")
	var solve: Dictionary = await Solver.new().solve(data, 1000, 3000)
	check(solve.status == "solved", "demo budget solver")
	if solve.status == "solved":
		var replay: Dictionary = await Witness.new().create(data, solve.commands)
		check(replay.status == "verified", "demo solver public replay")

func _springs() -> void:
	# 独立灰盒：左墙向右弹射，玩家在墙下触发，箱体同高并排。
	for grouped: bool in [false, true]:
		var data: Dictionary = fixture(true)
		data.required_features = ["voxel_grid", "voxel_height", "spring_walls"]
		if grouped: data.required_features.append("glue_boxes")
		data.required_features.append("weighted_boxes")
		data.actors[0].position = [1,2,0]
		data.actors[0].base_strength = 2
		data.maps[0].voxels.append({"position":[1,1,0],"kind":"wall"})
		data.boxes[0].position = [2,1,0]
		data.boxes[0].weight = 2
		data.boxes[1].position = [2,2,0] if grouped else [3,3,0]
		data.features = [{"id":"spring", "kind":"spring", "map_id":"main", "position":[1,1,0], "direction":"R", "range":2, "capacity":1}]
		if grouped: data.features.append({"id":"glue", "kind":"glue", "map_id":"main", "position":[0,2,0], "direction":"R", "mode":"bond"})
		check(Loader.validate(data).ok, "spring fixture structurally valid")
		var state: Dictionary = Rules.build_initial_state(data)
		if grouped: state.glue_groups = {"a":{"members":["a","b"],"anchor":""}}
		var snapshot: String = Codec.fingerprint(state)
		var reject: Dictionary = Rules.apply_command(data, state, {"type":"spring","direction":"U"})
		check(not reject.accepted and reject.reason == "spring_over_capacity" and Codec.fingerprint(reject.state) == snapshot, "single/group capacity refusal atomic")
		data.features[0].capacity = 2
		var launch: Dictionary = Rules.apply_command(data, state, {"type":"spring","direction":"U"})
		if grouped:
			check(not launch.accepted and launch.reason == "spring_over_capacity", "group sums mass 2+1 above capacity2")
			data.features[0].capacity = 3
			launch = Rules.apply_command(data, state, {"type":"spring","direction":"U"})
		check(launch.accepted and launch.state.boxes.a == Vector3i(4,1,0), "weight does not change spring distance")
		if grouped:
			check(launch.state.boxes.b == Vector3i(4,2,0), "group rigid launch")
			state.actors.player = Vector3i(1,1,0)
			var push: Dictionary = Rules.apply_command(data, state, {"type":"move","direction":"R"})
			check(not push.accepted and push.reason == "group_requires_transport", "strength2 group requires transport")

func _surfaces() -> void:
	for kind: String in ["ice", "portal"]:
		var data: Dictionary = fixture(true)
		data.required_features = ["voxel_grid", "voxel_height", "ice_floors" if kind == "ice" else "portal_tiles", "weighted_boxes"]
		data.actors[0].base_strength = 2
		data.boxes[0].weight = 2
		data.features = [{"id":"surface_a", "kind":kind, "map_id":"main", "position":[3,1,0]}]
		if kind == "portal":
			data.features[0].pair_id = "pair"
			data.features.append({"id":"surface_b", "kind":"portal", "map_id":"main", "position":[4,1,0], "pair_id":"pair"})
		check(Loader.validate(data).ok, "weighted surface fixture " + kind)
		var session: RefCounted = Session.new()
		session.configure(data)
		var before: String = Codec.fingerprint(session.state)
		var result: Dictionary = session.perform({"type":"move", "direction":"R"})
		check(result.accepted and result.state.boxes.a == Vector3i(4,1,0), "heavy cargo surface motion " + kind)
		check(session.undo() and Codec.fingerprint(session.state) == before, "heavy cargo surface undo " + kind)
