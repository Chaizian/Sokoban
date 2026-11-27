extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(40).timeout.connect(func() -> void: quit(2))
	var loaded: Dictionary = Loader.load_file("res://data/demos/spring_demo.json")
	check(loaded.ok, "demo strict schema valid")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var data: Dictionary = loaded.definition
	for field: String in ["kind", "map_id", "direction", "range", "capacity", "id", "position"]:
		var bad: Dictionary = data.duplicate(true)
		bad.features[0][field] = {"kind": "unknown", "map_id": "wrong", "direction": "Q", "range": 0, "capacity": 1.5, "id": "box_1", "position": [99, 2, 0]}[field]
		check(not Loader.validate(bad).ok, "reject malformed spring " + field)
	var bad: Dictionary = data.duplicate(true)
	bad.features.append(bad.features[0].duplicate(true))
	check(not Loader.validate(bad).ok, "duplicate spring rejected")
	bad = data.duplicate(true)
	bad.features[0].position = [2, 3, 0]
	check(not Loader.validate(bad).ok, "unanchored spring rejected")
	bad = data.duplicate(true)
	bad.required_features.pop_back()
	check(not Loader.validate(bad).ok, "spring needs explicit capability")
	bad = data.duplicate(true)
	bad.required_features = ["voxel_grid", "spring_walls"]
	check(not Loader.validate(bad).ok, "spring requires height")
	bad = data.duplicate(true)
	bad.features[0].range = 3
	check(Rules.Codec.content_hash(bad) != Rules.Codec.content_hash(data), "spring parameters affect content identity")
	var session := Session.new()
	session.configure(data)
	check(session.perform({"type": "spring", "direction": "U"}).accepted, "launch before resume")
	var directory: String = ProjectSettings.globalize_path("res://../.dev-logs/spring_store_%d" % Time.get_ticks_usec())
	var store := Store.new(directory)
	check(store.load_all().ok, "fresh campaign store")
	store.entries = [{"id": data.id, "definition": data}]
	check(store.save_session(0, session).ok, "save spring command resume")
	var other := Store.new(directory)
	check(other.load_all().ok, "reload persisted document")
	other.entries = [{"id": data.id, "definition": data}]
	var restored: Dictionary = other.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "spring resume replays exact state")
	if restored.ok:
		check(restored.session.undo() and restored.session.state.boxes.box_1 == Vector3i(2, 2, 0), "restored launch retains undo")
	# 缩短运输后目标，证明搜索支持spring，不用耗时搜索演示大图。
	var puzzle: Dictionary = data.duplicate(true)
	puzzle.goals[0].position = [6, 2, 0]
	var result: Dictionary = await Solver.new().solve(puzzle, 100, 2000)
	check(result.status == "solved" and result.commands == [{"type": "spring", "direction": "U"}], "solver finds public spring witness")
	for direction: String in "DDRRRRRRUUUULD":
		check(session.perform({"type": "move", "direction": direction}).accepted, "demo witness " + direction)
	check(session.state.completed and not session.state.failed, "demo witness wins after recovery route")
	print("SPRING_DATA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SPRING DATA FAIL: " + message)
