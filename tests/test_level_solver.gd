extends SceneTree
const Solver = preload("res://scripts/editor/level_solver.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var data: Dictionary = Loader.load_file("res://data/levels/c1_01.json").definition
	var solver := Solver.new()
	var result: Dictionary = await solver.solve(data, 3000, 5000)
	check(result.status == "solved", "solver finds classic witness")
	var session := Session.new()
	session.configure(data)
	for command: Dictionary in result.commands:
		check(session.perform(command).accepted, "witness replays through public session")
	check(session.state.completed, "solver witness actually completes")
	result = await solver.solve(data, 1, 5000)
	check(result.status == "unknown", "node budget cannot claim no solution")
	var impossible: Dictionary = data.duplicate(true)
	impossible.boxes[0].position = [1, 1, 0]
	check(Loader.validate(impossible).ok, "dead-corner fixture remains structurally valid")
	result = await solver.solve(impossible, 3000, 5000)
	check(result.status == "unsolvable", "only exhaustive search claims unsolvable")
	process_frame.connect(solver.cancel, CONNECT_ONE_SHOT)
	result = await solver.solve(data, 3000, 5000)
	check(result.status == "unknown" and result.reason.contains("取消"), "cancel returns unknown")
	var height: Dictionary = Loader.load_file("res://data/demos/height_demo.json").definition
	result = await solver.solve(height, 1, 5000)
	check(result.status == "unknown", "height search uses same explicit budget")
	var future: Dictionary = data.duplicate(true)
	future.required_features.append("future_material")
	result = await solver.solve(future)
	check(result.status == "unsupported", "unknown mechanic is unsupported rather than unsolvable")
	print("LEVEL_SOLVER: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SOLVER FAIL: " + message)
