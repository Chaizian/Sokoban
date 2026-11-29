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
	return {"schema_version":3,"ruleset":"sokoban","rules_version":2,"id":"tag_test","revision":1,"title":"标签测试","required_features":(["voxel_grid","voxel_height","tagged_goals"] if height else ["voxel_grid","tagged_goals"]),"root_map_id":"main","maps":[{"id":"main","bounds":{"width":7,"depth":5,"min_h":-1,"height":6},"voxels":voxels}],"actors":[{"id":"player","map_id":"main","position":[1,1,0],"base_strength":1,"abilities":[]}],"active_actor_id":"player","boxes":[{"id":"a","map_id":"main","position":[2,1,0],"tag":"circle","weight":1,"handles":[]},{"id":"b","map_id":"main","position":[3,3,0],"tag":"square","weight":1,"handles":[]}],"goals":[{"id":"ga","map_id":"main","position":[3,1,0],"accept_tag":"square"},{"id":"gb","map_id":"main","position":[3,3,0],"accept_tag":"circle"}],"features":[],"gates":[],"pickups":[],"containers":[],"initial_inventory":{"player":{"wall_bomb":0,"power_charge":0}}}
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for height: bool in [false, true]:
		var data: Dictionary = fixture(height)
		check(Loader.validate(data).ok, "tagged fixture accepted")
		var result: Dictionary = Rules.apply_command(data, Rules.build_initial_state(data), {"type":"move","direction":"R"})
		check(result.accepted and not result.state.completed, "geometrically full mismatch does not win")
		var full: Dictionary = data.duplicate(true)
		full.boxes[0].position = [3,1,0]
		check(Loader.validate(full).ok, "initial full mismatch allowed")
		check(not Goals.all_matched(data, result.state), "public all_matched rejects mismatch")
		check(Goals.matched_count(data, result.state) == 0, "wrong goals never count")
		var passed: Dictionary = Rules.apply_command(data, result.state, {"type":"move","direction":"R"})
		check(passed.accepted and passed.state.boxes.a == Vector3i(4,1,0), "wrong box can leave and actor can cross goal")
		var correct: Dictionary = data.duplicate(true)
		correct.goals[0].accept_tag = "circle"
		correct.goals[1].accept_tag = "square"
		check(Loader.validate(correct).ok, "correct fixture loads")
		var session: RefCounted = Session.new()
		session.configure(correct)
		var before: String = Codec.fingerprint(session.state)
		var blocked: Dictionary = session.perform({"type":"move","direction":"U"})
		check(not blocked.accepted and Codec.fingerprint(session.state) == before and session.history.is_empty(), "illegal command leaves full state and history unchanged")
		var won: Dictionary = session.perform({"type":"move","direction":"R"})
		check(won.accepted and won.state.completed and Goals.matched_count(correct, won.state) == 2, "correct pairing wins")
		check(won.events.filter(func(e: Dictionary) -> bool: return e.type == "completed").size() == 1, "single completion event")
		var repeated: Dictionary = session.perform({"type":"move","direction":"R"})
		check(not repeated.accepted and repeated.events.is_empty(), "no repeated completion")
		check(session.undo() and Codec.fingerprint(session.state) == before, "victory undo restores full state")
		check(not session.state.has("tags") and session.state.boxes.a is Vector3i, "no static runtime tags")
		var full_correct: Dictionary = correct.duplicate(true)
		full_correct.boxes[0].position = [3,1,0]
		check(not Loader.validate(full_correct).ok, "initial actual victory rejected")
		var solve: Dictionary = await Solver.new().solve(correct, 500, 2000)
		check(solve.status == "solved", "budget solver supports tagged goals")
		if solve.status == "solved":
			var proof: Dictionary = await Witness.new().create(correct, solve.commands)
			check(proof.status == "verified", "solver solution replay certifies")
			if proof.status == "verified":
				var disk_path: String = OS.get_environment("TEMP").path_join("tag_core_" + str(OS.get_process_id()) + ".json")
				var output: FileAccess = FileAccess.open(disk_path, FileAccess.WRITE)
				check(output != null, "open isolated disk witness")
				if output == null: continue
				output.store_string(JSON.stringify(proof.witness))
				output.flush()
				check(output.get_error() == OK, "write isolated disk witness")
				output.close()
				var input: FileAccess = FileAccess.open(disk_path, FileAccess.READ)
				var json_proof: Dictionary = JSON.parse_string(input.get_as_text())
				input.close()
				check(DirAccess.remove_absolute(disk_path) == OK, "remove isolated witness")
				var restored: Dictionary = await Witness.new().verify(correct, json_proof)
				check(restored.status == "verified", "JSON witness full state restoration")
		var wrong_proof: Dictionary = await Witness.new().create(data, [{"type":"move","direction":"R"}])
		check(wrong_proof.status == "invalid", "geometric wrong solution cannot certify")
		var limited: Dictionary = await Solver.new().solve(data, 1, 2000)
		check(limited.status == "unknown" and limited.commands.is_empty(), "budget exhaustion never certifies wrong solution")
		var replay_session: RefCounted = Session.new()
		replay_session.configure(data)
		var hashes: Array[String] = [Codec.fingerprint(replay_session.state)]
		for direction: String in "RRDLLU":
			var step: Dictionary = replay_session.perform({"type":"move","direction":direction})
			check(step.accepted, "long sequence accepted")
			if step.accepted: hashes.append(Codec.fingerprint(replay_session.state))
		while replay_session.undo():
			hashes.pop_back()
			check(Codec.fingerprint(replay_session.state) == hashes[-1], "whole sequence undo exact")
		check(Codec.fingerprint(replay_session.state) == Codec.fingerprint(Rules.build_initial_state(data)), "entire history restores start")
	for tag: String in Goals.TAGS:
		check(Goals.box_matches_goal({"tag":tag},{"accept_tag":tag}), "enum matches " + tag)
		for other: String in Goals.TAGS:
			if other != tag: check(not Goals.box_matches_goal({"tag":tag},{"accept_tag":other}), "no wildcard " + tag + other)
		var valid: Dictionary = fixture()
		for box: Dictionary in valid.boxes: box.tag = tag
		for goal: Dictionary in valid.goals: goal.accept_tag = tag
		check(Loader.validate(valid).ok, "enum accepted " + tag)
	for invalid: Variant in ["red", "", 7, null, true, ["circle"]]:
		for field: String in ["tag", "accept_tag"]:
			var bad: Dictionary = fixture()
			if field == "tag": bad.boxes[0].tag = invalid
			else: bad.goals[0].accept_tag = invalid
			check(not Loader.validate(bad).ok, "invalid enum " + str(invalid))
	for features: Array in [["voxel_grid"], ["tagged_goals","voxel_grid"], ["voxel_grid","tagged_goals","tagged_goals"], ["voxel_grid","tagged_goals","voxel_height"]]:
		var bad: Dictionary = fixture()
		bad.required_features = features
		check(not Loader.validate(bad).ok, "strict capability " + str(features))
	var unbalanced: Dictionary = fixture()
	unbalanced.goals[0].accept_tag = "triangle"
	var rejected: Dictionary = Loader.validate(unbalanced)
	check(not rejected.ok and str(rejected.errors).contains("triangle"), "per-tag count diagnostic")
	var tagged_neutral: Dictionary = fixture()
	for box: Dictionary in tagged_neutral.boxes: box.tag = "neutral"
	for goal: Dictionary in tagged_neutral.goals: goal.accept_tag = "neutral"
	var old: Dictionary = tagged_neutral.duplicate(true)
	old.required_features = ["voxel_grid"]
	check(Codec.content_hash(old) != Codec.content_hash(tagged_neutral), "capability adds rule semantics")
	# 磁力与元素的既有灰盒只增静态标签，不改变材质或元素。
	var magnetic: Dictionary = Loader.load_file("res://data/demos/magnet_demo.json").definition
	magnetic.required_features.append("tagged_goals")
	for box: Dictionary in magnetic.boxes: box.tag = "circle"
	for goal: Dictionary in magnetic.goals: goal.accept_tag = "circle"
	check(Loader.validate(magnetic).ok, "magnetic metal combines independently")
	for demo: String in ["water", "fire", "freeze"]:
		var loaded: Dictionary = Loader.load_file("res://data/demos/" + demo + "_demo.json")
		check(loaded.ok, "element demo available " + demo)
		if not loaded.ok: continue
		var combined: Dictionary = loaded.definition
		combined.required_features.append("tagged_goals")
		for box: Dictionary in combined.boxes: box.tag = "triangle"
		for goal: Dictionary in combined.goals: goal.accept_tag = "triangle"
		check(Loader.validate(combined).ok, "element combines independently " + demo)
	# 基线由标签功能前的冻结源码副本独立进程生成，避免以新代码验证自身。
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/verification/tagged-goals-baseline.json"))
	check(baseline.size() == 12, "pre-tag twelve-level identity baseline")
	for id: String in baseline:
		var loaded: Dictionary = Loader.load_file((("res://tests/fixtures/chapter" + id.substr(1,2) + "_revision1/") if not id.begins_with("c01_") else "res://data/levels/") + id + ".json")
		check(loaded.ok, "old level validates " + id)
		if loaded.ok:
			check(Codec.content_hash(loaded.definition) == baseline[id].content_hash, "old content identity unchanged " + id)
			check(Rules.fingerprint(Rules.build_initial_state(loaded.definition)) == baseline[id].initial_state_hash, "old initial state unchanged " + id)
	print("TAGGED_GOALS checks: ", checks, " failures: ", failures)
	quit(1 if failures else 0)
