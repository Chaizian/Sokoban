extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
const Fixture = preload("res://tests/glue_fixture.gd")
const Controls = preload("res://scripts/ui/context_controls.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(40).timeout.connect(func() -> void: quit(2))
	var loaded: Dictionary = Loader.load_file("res://data/demos/glue_demo.json")
	check(loaded.ok, "glue demo validates")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var data: Dictionary = loaded.definition
	for field: String in ["kind", "mode", "direction", "id", "position", "map_id"]:
		var bad: Dictionary = data.duplicate(true)
		bad.features[1][field] = {"kind": "unknown", "mode": "temporary", "direction": "Q", "id": "box_1", "position": [5, 3, 1], "map_id": "other"}[field]
		check(not Loader.validate(bad).ok, "invalid glue " + field)
	var bad: Dictionary = data.duplicate(true)
	bad.required_features.erase("glue_boxes")
	check(not Loader.validate(bad).ok, "glue requires capability")
	bad = data.duplicate(true)
	bad.features[1].capacity = 3
	check(not Loader.validate(bad).ok, "extra glue properties rejected")
	var hint_state: Dictionary = Rules.build_initial_state(data)
	hint_state.actors.actor_1 = Vector3i(3, 1, 1)
	hint_state.boxes.box_2 = Vector3i(1, 4, 1)
	check(Controls.blocked_hint(data, hint_state).contains("两"), "single cargo explains minimum group requirement")
	var light: Dictionary = data.duplicate(true)
	light.features[0].capacity = 1
	hint_state = Rules.build_initial_state(light)
	hint_state.actors.actor_1 = Vector3i(3, 1, 1)
	hint_state = Rules.apply_command(light, hint_state, {"type": "glue", "direction": "L"}).state
	hint_state.actors.actor_1 = Vector3i(1, 3, 1)
	check(Controls.blocked_hint(light, hint_state).contains("承载"), "overweight group explains spring capacity")
	var session := Session.new()
	session.configure(data)
	var initial: String = Rules.fingerprint(session.state)
	var directory: String = ProjectSettings.globalize_path("res://../.dev-logs/glue_store_%d" % Time.get_ticks_usec())
	var store := Store.new(directory)
	check(store.load_all().ok, "isolated store loads")
	store.entries = [{"id": data.id, "definition": data}]
	var sequence: Array[Dictionary] = Fixture.commands()
	for index: int in range(sequence.size()):
		var result: Dictionary = session.perform(sequence[index])
		check(result.accepted and not session.state.failed, "demo action %d %s: %s" % [index, sequence[index], result.reason])
		if not result.accepted: break
		if index == 13:
			check(session.state.boxes.box_2 == Vector3i(6, 3, 1) and session.state.glue_groups.size() == 1, "group supports overhang at landing")
			check(store.save_session(0, session).ok, "save rigid group session")
			var other := Store.new(directory)
			check(other.load_all().ok, "read group resume from disk")
			other.entries = [{"id": data.id, "definition": data}]
			var restored: Dictionary = other.restore_session()
			check(restored.ok and Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "resume reconstructs bonds positions and counters")
	check(session.state.completed and session.state.glue_groups.is_empty(), "full glue launch release delivery wins")
	var proof: Dictionary = await Witness.new().create(data, sequence)
	check(proof.status == "verified", "glue witness issues through public replay: " + proof.reason)
	if proof.status == "verified": check((await Witness.new().verify(data, proof.witness)).status == "verified", "glue witness verifies")
	while session.undo(): pass
	check(Rules.fingerprint(session.state) == initial, "whole chain undoes exact state")
	var puzzle: Dictionary = data.duplicate(true)
	var voxels: Array = []
	for y: int in range(6):
		for x: int in range(8): voxels.append({"position": [x, y, -1], "kind": "stone"})
	voxels.append({"position": [2, 2, 0], "kind": "wall"})
	voxels.append({"position": [1, 3, 0], "kind": "wall"})
	puzzle.maps[0].bounds = {"width": 8, "depth": 6, "min_h": -1, "height": 6}
	puzzle.maps[0].voxels = voxels
	puzzle.actors[0].position = [1, 2, 0]
	puzzle.boxes[0].position = [2, 3, 0]
	puzzle.boxes[1].position = [3, 3, 0]
	puzzle.goals[0].position = [4, 3, 0]
	puzzle.goals[1].position = [5, 3, 0]
	puzzle.features = [{"id": "glue", "kind": "glue", "map_id": "main", "position": [2, 2, 0], "direction": "D", "mode": "bond"}, {"id": "spring", "kind": "spring", "map_id": "main", "position": [1, 3, 0], "direction": "R", "range": 2, "capacity": 2}]
	check(Loader.validate(puzzle).ok, "solver group fixture valid")
	var solved: Dictionary = await Solver.new().solve(puzzle, 300, 2000)
	check(solved.status == "solved" and solved.commands == [{"type": "glue", "direction": "R"}, {"type": "spring", "direction": "D"}], "solver keeps distinct group state and finds bond launch solution")
	print("GLUE_DATA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GLUE DATA FAIL: " + message)
