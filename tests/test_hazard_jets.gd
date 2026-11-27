extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Base = preload("res://tests/test_collapse_rules.gd")
const Hazard = preload("res://scripts/core/hazard_field.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const World = preload("res://scripts/core/voxel_world.gd")
var failures: int = 0
var checks: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("JET FAIL: " + message)
func _initialize() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "exact chain loads")
	var state: Dictionary = Rules.build_initial_state(data)
	var before: String = Rules.fingerprint(state)
	check(Hazard.cells(data, state, "main") == [Vector3i(1, 2, 0)], "box stops ray excluding blocker and source")
	check(Rules.fingerprint(state) == before, "field query is read only")
	for kind: String in ["stone", "wall", "breakable", "rock", "box"]:
		var d: Dictionary = fixture()
		var st: Dictionary = Rules.build_initial_state(d)
		st.boxes.box_1 = Vector3i(4, 4, 0)
		if kind in ["stone", "wall", "breakable"]:
			d.maps[0].voxels.append({"position": [3, 2, 0], "kind": kind})
		elif kind == "rock": st.rocks.rock_1 = Vector3i(3, 2, 0)
		else: st.boxes.box_1 = Vector3i(3, 2, 0)
		check(Hazard.cells(d, st, "main") == [Vector3i(1, 2, 0), Vector3i(2, 2, 0)], kind + " same-height blocks")
		if kind in ["stone", "wall", "breakable"]:
			d.maps[0].voxels[-1].position[2] = 1
		elif kind == "rock": st.rocks.rock_1.z = 1
		else: st.boxes.box_1.z = 1
		check(Hazard.cells(d, st, "main").size() == 5, kind + " other height does not block")
	var session := Session.new()
	session.configure(data)
	before = Rules.fingerprint(session.state)
	var result: Dictionary = session.perform({"type": "move", "direction": "U"})
	check(result.accepted and session.state.failed and not session.state.completed, "moving shield immediately fails despite box reaching goal")
	check(result.events.any(func(e: Dictionary) -> bool: return e.get("reason") == "hazard_contact"), "contact failure event")
	check(not result.events.any(func(e: Dictionary) -> bool: return e.type == "completed"), "no victory event on failure")
	check(session.undo() and Rules.fingerprint(session.state) == before, "full failed transaction undo")
	check(Hazard.cells(data, session.state, "main") == [Vector3i(1, 2, 0)], "undo restores derived field")
	var bad: Dictionary = fixture()
	bad.actors[0].position = [1, 2, 0]
	check(not Loader.validate(bad).ok, "initial contact rejected")
	bad = fixture()
	bad.actors[0].position = [0, 2, 1]
	check(not Loader.validate(bad).ok, "initial actor on nozzle rejected")
	bad = fixture()
	bad.boxes[0].position = [0, 2, 1]
	check(not Loader.validate(bad).ok, "initial box on nozzle rejected")
	bad = fixture()
	bad.rocks[0].position = [0, 2, 1]
	check(not Loader.validate(bad).ok, "initial rock on nozzle rejected")
	session.configure(data)
	session.state.actors.actor_1 = Vector3i(0, 3, 0)
	before = Rules.fingerprint(session.state)
	check(not session.perform({"type": "climb", "direction": "U"}).accepted and Rules.fingerprint(session.state) == before, "nozzle cannot be climbed")
	check(not World.new(data, state).has_support("main", Vector3i(0, 2, 1)), "nozzle cannot support")
	for field: String in ["id", "map_id", "position", "direction", "range"]:
		for value: Variant in {"id": ["box_1", "main", "rock_1", "goal_1", "actor_1", "BAD"], "map_id": ["missing", null], "position": [[0.5, 2, 0], [0, 2], [6, 2, 0], [0, 2, 9], [1, 1, 0]], "direction": ["X", null, 4], "range": [0, 25, 1.5, null]}[field]:
			bad = fixture()
			bad.hazards[0][field] = value
			check(not Loader.validate(bad).ok, "invalid " + field + str(value))
		bad = fixture()
		bad.hazards[0].erase(field)
		check(not Loader.validate(bad).ok, "missing " + field)
	for value: Variant in [null, {}, [], [1]]:
		bad = fixture()
		bad.hazards = value
		check(not Loader.validate(bad).ok, "invalid hazards array")
	bad = fixture()
	bad.hazards.append(bad.hazards[0].duplicate(true))
	check(not Loader.validate(bad).ok, "duplicate hazard ID")
	bad = fixture()
	bad.erase("hazards")
	check(not Loader.validate(bad).ok, "hazards required")
	bad = fixture()
	bad.required_features.pop_back()
	check(not Loader.validate(bad).ok, "old capability rejects hazards")
	check(Hazard.cells(bad, state, "main").is_empty(), "disabled field empty")
	bad = fixture()
	for i: int in range(16): bad.hazards.append(bad.hazards[0].duplicate(true))
	check(not Loader.validate(bad).ok, "17 hazards rejected")
	# 墙上喷口仍不允许角色进入墙顶；拒绝后不能穿入喷口。
	session.configure(data)
	session.state.actors.actor_1 = Vector3i(1, 2, 1)
	result = session.perform({"type": "move", "direction": "L"})
	check(not result.accepted and session.state.actors.actor_1 == Vector3i(1, 2, 1), "wall-top nozzle remains inaccessible without mutating actor")
	var demo: Dictionary = Loader.load_file("res://data/demos/jets_demo.json")
	if demo.ok:
		session.configure(demo.definition)
		for direction: String in "LDDR": session.perform({"type": "move", "direction": direction})
		check(session.state.completed and not session.state.failed, "demo success witness")
		session.configure(demo.definition)
		for direction: String in "DLU": session.perform({"type": "move", "direction": direction})
		check(session.state.failed and not session.state.completed, "demo failure witness")
	else: check(false, "demo loads " + str(demo.errors))
	print("HAZARD_JETS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
static func fixture() -> Dictionary:
	var data: Dictionary = Base.fixture()
	data.required_features.append_array(["falling_rocks", "hazard_jets"])
	data.maps[0].voxels = data.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position[2] == -1)
	data.maps[0].voxels.append({"position": [0, 2, 0], "kind": "wall"})
	data.actors[0].position = [2, 3, 0]
	data.boxes[0].position = [2, 2, 0]
	data.goals[0].position = [2, 1, 0]
	data.rocks = [{"id": "rock_1", "map_id": "main", "position": [5, 5, 0]}]
	data.hazards = [{"id": "jet_1", "map_id": "main", "position": [0, 2, 0], "direction": "R", "range": 5}]
	return data
