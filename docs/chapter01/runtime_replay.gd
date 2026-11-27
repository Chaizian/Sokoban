extends SceneTree
## 只验证设计候选，不修改目录、玩家存档或运行场景。
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	var reports: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	for id: String in ["c01_01", "c01_02", "c01_03"]:
		var loaded: Dictionary = Loader.load_file("res://docs/chapter01/" + id + ".json")
		check(loaded.ok, id + " schema2 validation")
		if not loaded.ok:
			continue
		var session := Session.new()
		session.configure(loaded.definition)
		var initial: String = Rules.fingerprint(session.state)
		var report: Dictionary = reports[id]
		for direction: String in str(report.solution).to_upper():
			check(session.perform({"type": "move", "direction": direction}).accepted, id + " legal move")
		check(session.state.completed, id + " completed")
		check(session.state.move_count == int(report.moves), id + " move count")
		check(session.state.push_count == int(report.pushes), id + " push count")
		var final_hash: String = Rules.fingerprint(session.state)
		for index: int in range(int(report.moves)):
			check(session.undo(), id + " undo")
		check(Rules.fingerprint(session.state) == initial, id + " exact initial restored")
		for direction: String in str(report.solution).to_upper():
			check(session.perform({"type": "move", "direction": direction}).accepted, id + " replay after undo")
		check(Rules.fingerprint(session.state) == final_hash, id + " deterministic replay")
		print("CHAPTER01 %s: moves=%d pushes=%d completed=%s final_hash=%s" % [id, session.state.move_count, session.state.push_count, session.state.completed, final_hash])
	print("CHAPTER01_RUNTIME: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func check(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAPTER01 FAIL: " + context)
