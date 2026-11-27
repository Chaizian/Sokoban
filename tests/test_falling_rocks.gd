extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Base = preload("res://tests/test_collapse_rules.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	var data: Dictionary = fixture()
	check(Loader.validate(data).ok, "rock capability loads stable stacked initial state")
	var session := Session.new()
	session.configure(data)
	var initial: String = Rules.fingerprint(session.state)
	check(session.state.rocks.rock_high == Vector3i(2, 2, 2), "initial state stable without command")
	var result: Dictionary = session.perform({"type": "wall_bomb", "direction": "R"})
	check(result.accepted and not session.state.failed and session.state.rocks.rock_low == Vector3i(2, 2, 0) and session.state.rocks.rock_high == Vector3i(2, 2, 1), "stack falls bottom up in one transaction")
	var fallen: String = Rules.fingerprint(session.state)
	check(not session.perform({"type": "move", "direction": "R"}).accepted and Rules.fingerprint(session.state) == fallen, "rock blocks movement and cannot be pushed")
	check(not session.perform({"type": "wall_bomb", "direction": "R"}).accepted, "rock cannot be bombed")
	check(session.undo() and Rules.fingerprint(session.state) == initial, "undo entire collapse")
	session.perform({"type": "wall_bomb", "direction": "R"})
	check(Rules.fingerprint(session.state) == fallen, "command replay restores full state")
	for group: String in ["boxes", "actors"]:
		var mixed: Dictionary = fixture()
		mixed[group][0].position = [2, 2, 3]
		check(Loader.validate(mixed).ok, "rock supports " + group)
		session.configure(mixed)
		session.perform({"type": "move", "direction": "L"} if group == "actors" else {"type": "wall_bomb", "direction": "R"})
		if group == "boxes": check(session.state.boxes.box_1 == Vector3i(2, 2, 2), "box falls after lower rocks")
	var on_box: Dictionary = fixture()
	on_box.boxes[0].position = [2, 2, 1]
	on_box.rocks[0].position = [2, 2, 2]
	on_box.rocks[1].position = [2, 2, 3]
	check(Loader.validate(on_box).ok, "box supports rocks")
	session.configure(on_box)
	session.perform({"type": "wall_bomb", "direction": "R"})
	check(not session.state.failed and session.state.boxes.box_1 == Vector3i(2, 2, 0) and session.state.rocks.rock_low == Vector3i(2, 2, 1), "rocks stop on settled box")
	var pit: Dictionary = fixture()
	pit.maps[0].voxels = pit.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [2, 2, -1])
	session.configure(pit)
	initial = Rules.fingerprint(session.state)
	result = session.perform({"type": "wall_bomb", "direction": "R"})
	check(result.accepted and session.state.failed, "rock falls out of bounds")
	check(session.undo() and Rules.fingerprint(session.state) == initial, "fatal fall undo")
	session.configure(data)
	session.state.rocks.rock_low = Vector3i(1, 2, 2)
	initial = Rules.fingerprint(session.state)
	result = session.perform({"type": "wall_bomb", "direction": "R"})
	check(session.state.failed and result.events.any(func(e: Dictionary) -> bool: return e.get("reason") == "crushed"), "rock crushes actor")
	check(session.undo() and Rules.fingerprint(session.state) == initial, "crush undo")
	for value: Variant in [null, {}, [], [1]]:
		var bad: Dictionary = fixture()
		bad.rocks = value
		check(not Loader.validate(bad).ok, "invalid rocks rejected")
	for field: String in ["id", "map_id", "position"]:
		var bad: Dictionary = fixture()
		bad.rocks[0][field] = {"id": "box_1", "map_id": "missing", "position": [99, 2, 0]}[field]
		check(not Loader.validate(bad).ok, "invalid rock " + field)
	var bad: Dictionary = fixture()
	bad.rocks[0].position = [1, 2, 0]
	check(not Loader.validate(bad).ok, "rock actor overlap rejected")
	bad = fixture()
	bad.rocks[0].position = [1, 1, 3]
	check(not Loader.validate(bad).ok, "floating initial rock rejected")
	bad = fixture()
	bad.erase("rocks")
	check(not Loader.validate(bad).ok, "rocks required")
	bad = fixture()
	bad.required_features.pop_back()
	check(not Loader.validate(bad).ok, "old capability rejects rocks field")
	var goal: Dictionary = fixture()
	goal.goals[0].position = [2, 2, 3]
	check(Loader.validate(goal).ok, "goal on rock support allowed")
	var reversed: Dictionary = fixture()
	reversed.rocks.reverse()
	session.configure(reversed)
	session.perform({"type": "wall_bomb", "direction": "R"})
	check(Rules.fingerprint(session.state) == fallen, "JSON rock ordering does not affect settlement")
	bad = fixture()
	for index: int in range(63): bad.rocks.append(bad.rocks[0].duplicate(true))
	check(not Loader.validate(bad).ok, "65 rocks rejected")
	var old: Dictionary = Base.fixture()
	check(not Rules.build_initial_state(old).has("rocks"), "old runtime shape unchanged")
	print("FALLING_ROCKS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
static func fixture() -> Dictionary:
	var data: Dictionary = Base.fixture()
	data.required_features.append("falling_rocks")
	data.boxes[0].position = [4, 4, 0]
	data.goals[0].position = [3, 4, 0]
	data.rocks = [{"id": "rock_low", "map_id": "main", "position": [2, 2, 1]}, {"id": "rock_high", "map_id": "main", "position": [2, 2, 2]}]
	return data
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ROCK FAIL: " + message)
