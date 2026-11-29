extends SceneTree
## 由tools/verify_tagged_resume.ps1在隔离源码副本的三个独立进程执行。
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Goals = preload("res://scripts/core/goal_rules.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.has("--directory") or not args.has("--catalog"):
		printerr("FAIL: run via tools/verify_tagged_resume.ps1")
		quit(1)
		return
	var directory: String = args[args.find("--directory") + 1]
	var catalog: String = args[args.find("--catalog") + 1]
	var store := Store.new(directory, catalog)
	check(store.load_all().ok and store.entries.size() == 1, "isolated catalog loads")
	if store.entries.size() != 1: quit(1); return
	var report_path: String = args[args.find("--report") + 1] if args.has("--report") else "res://docs/tagged-goals-witness.json"
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(report_path))
	var checkpoint: Array = report.get("checkpoint_commands", report.get("wrong_fill_commands", []))
	check(not checkpoint.is_empty(), "checkpoint must exercise actual commands")
	if args.has("--save"):
		var session := Session.new()
		session.configure(store.entries[0].definition)
		for command: Dictionary in checkpoint: check(session.perform(command).accepted, "checkpoint move")
		if session.definition.id == "power_resources_demo":
			check(session.state.get("power_boost", {}).get(session.state.active_actor_id, false) and not session.state.get("collected_pickups", []).is_empty(), "checkpoint contains actual pickup and active boost")
		if session.definition.id == "contextual_climbing_demo":
			check(session.state.actors[session.state.active_actor_id].z > 0 and session.definition.required_features.has("contextual_climbing") and not session.definition.ladders.is_empty(), "checkpoint contains actual climbed height and ladder definition")
		check(not session.state.completed and Goals.matched_count(session.definition, session.state) == 0, "checkpoint remains incomplete")
		check(store.save_session(0, session).ok, "checkpoint saved")
	elif args.has("--restore"):
		var restored: Dictionary = store.restore_session()
		check(restored.ok, "independent process restores")
		if restored.ok:
			var session: RefCounted = restored.session
			var expected := Session.new()
			expected.configure(store.entries[0].definition)
			for command: Dictionary in checkpoint: expected.perform(command)
			check(Rules.fingerprint(session.state) == Rules.fingerprint(expected.state) and session.history.size() == checkpoint.size(), "persisted full state and history exact")
			check(not session.state.completed and Goals.matched_count(session.definition, session.state) == 0, "restoration cannot convert mismatch to victory")
			for command: Dictionary in checkpoint: check(session.undo(), "restored undo")
			check(Rules.fingerprint(session.state) == Rules.fingerprint(Rules.build_initial_state(session.definition)), "restored undo returns exact start")
			for command: Dictionary in report.commands: check(session.perform(command).accepted, "correct witness")
			check(session.state.completed and store.record_complete(0, session).ok, "correct match persists completion")
	else:
		check(args.has("--confirm"), "known phase")
		check(store.is_completed(0) and not store.has_resume() and store.first_unfinished() == -1, "third process sees completion and cleared resume")
		var record: Dictionary = store.profile.completed[0]
		check(record.best_moves == report.moves and record.best_pushes == report.pushes, "persisted tagged scores")
	print("TAGGED_PROCESS: %d checks, %d failures; phase=%s" % [checks, failures, str(args)])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
