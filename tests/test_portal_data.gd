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
	var loaded: Dictionary = Loader.load_file("res://data/demos/portal_demo.json")
	check(loaded.ok, "portal demo validates")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var data: Dictionary = loaded.definition
	for field: String in ["pair_id", "position", "id", "kind", "map_id"]:
		var bad: Dictionary = data.duplicate(true)
		bad.features[0][field] = {"pair_id": "../bad", "position": [99, 0, 0], "id": "box_1", "kind": "unknown", "map_id": "other"}[field]
		check(not Loader.validate(bad).ok, "bad portal " + field)
	var bad: Dictionary = data.duplicate(true)
	bad.features.pop_back()
	check(not Loader.validate(bad).ok, "unpaired rejected")
	bad = data.duplicate(true)
	bad.features[1].pair_id = "pair_b"
	check(not Loader.validate(bad).ok, "two unmatched groups rejected")
	bad = data.duplicate(true)
	bad.features[1].position = bad.features[0].position.duplicate()
	check(not Loader.validate(bad).ok, "coincident endpoints rejected")
	bad = data.duplicate(true)
	bad.features[0].range = 3
	check(not Loader.validate(bad).ok, "extra portal property rejected")
	bad = data.duplicate(true)
	bad.required_features.erase("portal_tiles")
	check(not Loader.validate(bad).ok, "explicit portal ability required")
	var combined: Dictionary = Loader.load_file("res://data/demos/spring_demo.json").definition
	combined.required_features.append("portal_tiles")
	combined.features.append({"id": "gate_1", "kind": "portal", "map_id": "main", "position": [6, 2, 0], "pair_id": "gate"})
	combined.features.append({"id": "gate_2", "kind": "portal", "map_id": "main", "position": [7, 4, 0], "pair_id": "gate"})
	check(Loader.validate(combined).ok, "spring portal pair validates")
	var result: Dictionary = Rules.apply_command(combined, Rules.build_initial_state(combined), {"type": "spring", "direction": "U"})
	check(result.accepted and result.state.boxes.box_1 == Vector3i(7, 4, 0) and result.state.action_count == 1, "spring lands through portal in one transaction")
	combined = Loader.load_file("res://data/demos/ice_demo.json").definition
	combined.required_features.append("portal_tiles")
	combined.features.pop_back()
	combined.features.append({"id": "gate_1", "kind": "portal", "map_id": "main", "position": [5, 3, 0], "pair_id": "gate"})
	combined.features.append({"id": "gate_2", "kind": "portal", "map_id": "main", "position": [6, 2, 0], "pair_id": "gate"})
	check(Loader.validate(combined).ok, "ice portal pair validates")
	result = Rules.apply_command(combined, Rules.build_initial_state(combined), {"type": "move", "direction": "R"})
	check(result.accepted and result.state.boxes.box_1 == Vector3i(6, 2, 0) and result.state.push_count == 1, "slide exits onto portal then transits")
	var session := Session.new()
	session.configure(data)
	for direction: String in "URRRRR": check(session.perform({"type": "move", "direction": direction}).accepted, "witness clear " + direction)
	var directory: String = ProjectSettings.globalize_path("res://../.dev-logs/portal_store_%d" % Time.get_ticks_usec())
	var store := Store.new(directory)
	check(store.load_all().ok, "load isolated store")
	store.entries = [{"id": data.id, "definition": data}]
	check(store.save_session(0, session).ok, "save transited actor")
	var other := Store.new(directory)
	check(other.load_all().ok, "reload persisted document")
	other.entries = [{"id": data.id, "definition": data}]
	var restored: Dictionary = other.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "transit resume exact state")
	var puzzle: Dictionary = data.duplicate(true)
	puzzle.boxes.pop_back()
	puzzle.goals.pop_back()
	puzzle.goals[0].position = [6, 2, 0]
	result = await Solver.new().solve(puzzle, 100, 2000)
	check(result.status == "solved" and result.commands == [{"type": "move", "direction": "R"}], "solver shares teleport rules")
	for direction: String in "ULLDRUURRRRD": check(session.perform({"type": "move", "direction": direction}).accepted, "witness cargo " + direction)
	check(session.state.completed and not session.state.failed, "full portal witness wins")
	print("PORTAL_DATA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PORTAL DATA FAIL: " + message)
