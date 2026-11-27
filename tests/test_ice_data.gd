extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(40).timeout.connect(func() -> void: quit(2))
	var loaded: Dictionary = Loader.load_file("res://data/demos/ice_demo.json")
	check(loaded.ok, "ice demo validates")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var data: Dictionary = loaded.definition
	for field: String in ["kind", "id", "position", "map_id"]:
		var bad: Dictionary = data.duplicate(true)
		bad.features[0][field] = {"kind": "spring", "id": "box_1", "position": [0, 0, 0], "map_id": "wrong"}[field]
		check(not Loader.validate(bad).ok, "ice rejects invalid " + field)
	var bad: Dictionary = data.duplicate(true)
	bad.features[0].direction = "R"
	check(not Loader.validate(bad).ok, "ice rejects extra spring properties")
	bad = data.duplicate(true)
	bad.features[1].position = bad.features[0].position.duplicate()
	check(not Loader.validate(bad).ok, "duplicate ice position rejected")
	bad = data.duplicate(true)
	bad.required_features.pop_back()
	check(not Loader.validate(bad).ok, "ice requires capability")
	bad = data.duplicate(true)
	bad.maps[0].voxels = bad.maps[0].voxels.filter(func(v: Dictionary) -> bool: return Vector3i(v.position[0], v.position[1], v.position[2]) != Vector3i(3, 3, -1))
	check(not Loader.validate(bad).ok, "ice needs fixed floor")
	var combined: Dictionary = Loader.load_file("res://data/demos/spring_demo.json").definition
	combined.required_features.append("ice_floors")
	for x: int in [6, 7]: combined.features.append({"id": "ice_%d" % x, "kind": "ice", "map_id": "main", "position": [x, 2, 0]})
	check(Loader.validate(combined).ok, "spring and ice independent feature combination")
	var result: Dictionary = Rules.apply_command(combined, Rules.build_initial_state(combined), {"type": "spring", "direction": "U"})
	check(result.accepted and result.state.boxes.box_1 == Vector3i(7, 2, 0), "spring landing slides then stops at wall")
	check(result.state.action_count == 1 and result.events.any(func(e: Dictionary) -> bool: return e.type == "entity_slid"), "combined action once with sliding event")
	var session := Session.new()
	session.configure(data)
	check(session.perform({"type": "move", "direction": "R"}).accepted, "slide before persistence")
	var directory: String = ProjectSettings.globalize_path("res://../.dev-logs/ice_store_%d" % Time.get_ticks_usec())
	var store := Store.new(directory)
	check(store.load_all().ok, "load isolated store")
	store.entries = [{"id": data.id, "definition": data}]
	check(store.save_session(0, session).ok, "save slid state by command")
	var other := Store.new(directory)
	check(other.load_all().ok, "read disk document")
	other.entries = [{"id": data.id, "definition": data}]
	var restored: Dictionary = other.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "ice resume exact state from replay")
	var puzzle: Dictionary = data.duplicate(true)
	puzzle.goals[1].position = [6, 3, 0]
	result = await Solver.new().solve(puzzle, 100, 2000)
	check(result.status == "solved" and result.commands == [{"type": "move", "direction": "R"}], "solver uses same ice resolver")
	for direction: String in "URRRRD":
		check(session.perform({"type": "move", "direction": direction}).accepted, "ice witness " + direction)
	check(session.state.completed and not session.state.failed, "ice witness wins")
	print("ICE_DATA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ICE DATA FAIL: " + message)
