extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Document = preload("res://scripts/editor/editor_document.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var failures: int = 0
var checks: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	create_timer(110).timeout.connect(func() -> void: quit(2))
	var loaded: Dictionary = Loader.load_file("res://data/demos/power_resources_demo.json")
	check(loaded.ok, "fixture valid")
	if not loaded.ok:
		print(loaded.errors)
		quit(1)
		return
	var d: Dictionary = loaded.definition
	var session: RefCounted = Session.new()
	session.configure(d)
	var initial: String = Rules.fingerprint(session.state)
	check(not session.perform({"type":"power_push"}).accepted, "no resource")
	check(Rules.fingerprint(session.state) == initial, "failure preserves all state")
	check(session.perform({"type":"move","direction":"R"}).accepted, "pickup")
	check(session.state.inventory.player.power_charge == 1 and session.state.collected_pickups == ["charge"], "pickup inventory")
	check(session.perform({"type":"power_push"}).accepted, "activate")
	var checkpoint: String = Rules.fingerprint(session.state)
	check(session.state.power_boost.player and not session.state.completed, "live boost checkpoint")
	check(not session.perform({"type":"power_push"}).accepted and Rules.fingerprint(session.state) == checkpoint, "repeat rejected")
	check(not session.perform({"type":"power_push","direction":"R"}).accepted, "no fake direction")
	check(session.perform({"type":"move","direction":"R"}).accepted and session.state.completed and not session.state.power_boost.player, "heavy push consumes")
	check(session.undo() and Rules.fingerprint(session.state) == checkpoint, "undo heavy")
	check(session.undo() and session.state.inventory.player.power_charge == 1 and not session.state.power_boost.player, "undo activation")
	check(session.undo() and Rules.fingerprint(session.state) == initial, "undo pickup")
	session.restart()
	check(Rules.fingerprint(session.state) == initial, "restart resets resources and history")
	var denied: Dictionary = d.duplicate(true)
	denied.actors[0].abilities = []
	denied.initial_inventory.player.power_charge = 1
	check(not Rules.apply_command(denied, Rules.build_initial_state(denied), {"type":"power_push"}).accepted, "permission")
	var light: Dictionary = d.duplicate(true)
	light.boxes[0].weight = 1
	light.goals[0].position = [5,2,0]
	var s: Dictionary = Rules.build_initial_state(light)
	for command: Dictionary in [{"type":"move","direction":"R"},{"type":"power_push"},{"type":"move","direction":"R"}]: s = Rules.apply_command(light,s,command).state
	check(s.power_boost.player, "light push preserves boost")
	var blocked: Dictionary = Rules.apply_command(light,s,{"type":"move","direction":"U"})
	check(blocked.accepted and blocked.state.power_boost.player, "walk preserves boost")
	var strong: Dictionary = d.duplicate(true)
	strong.actors[0].base_strength = 2
	var strong_state: Dictionary = Rules.build_initial_state(strong)
	for command: Dictionary in [{"type":"move","direction":"R"},{"type":"power_push"},{"type":"move","direction":"R"}]: strong_state = Rules.apply_command(strong,strong_state,command).state
	check(not strong_state.power_boost.player, "base strength2 heavy consumes boost")
	var blocked_state: Dictionary = Rules.build_initial_state(d)
	for command: Dictionary in [{"type":"move","direction":"R"},{"type":"power_push"},{"type":"move","direction":"U"}]: blocked_state = Rules.apply_command(d,blocked_state,command).state
	var before_block: String = Rules.fingerprint(blocked_state)
	check(not Rules.apply_command(d,blocked_state,{"type":"move","direction":"U"}).accepted and Rules.fingerprint(blocked_state) == before_block and blocked_state.power_boost.player, "blocked move preserves active boost")
	var bomb: Dictionary = d.duplicate(true)
	bomb.required_features.insert(2,"voxel_collapse")
	bomb.pickups[0].item = "wall_bomb"
	check(Loader.validate(bomb).ok, "bomb pickup with capability")
	var bomb_state: Dictionary = Rules.apply_command(bomb,Rules.build_initial_state(bomb),{"type":"move","direction":"R"}).state
	check(bomb_state.inventory.player.wall_bomb == 1, "bomb pickup inventory")
	var bad: Dictionary = d.duplicate(true)
	bad.pickups[0].amount = 10
	check(not Loader.validate(bad).ok, "capacity rejects")
	for value: Variant in [true, 1.5, -1, 10, "1"]:
		var invalid: Dictionary = d.duplicate(true)
		invalid.pickups[0].amount = value
		check(not Loader.validate(invalid).ok, "strict pickup amount " + str(value))
	var covered: Dictionary = d.duplicate(true)
	covered.pickups[0].position = [4,2,0]
	covered.goals[0].position = [5,2,0]
	covered.actors[0].base_strength = 2
	var covered_state: Dictionary = Rules.build_initial_state(covered)
	for direction: String in ["R","R"]: covered_state = Rules.apply_command(covered,covered_state,{"type":"move","direction":direction}).state
	check(covered_state.collected_pickups.is_empty(), "box covers without collecting")
	covered_state = Rules.apply_command(covered,covered_state,{"type":"move","direction":"R"}).state
	check(covered_state.collected_pickups == ["charge"], "actor enters uncovered pickup")
	var sorted_data: Dictionary = d.duplicate(true)
	sorted_data.pickups.append({"id":"aaa","map_id":"main","position":[2,1,0],"item":"power_charge","amount":1})
	var sorted_state: Dictionary = Rules.build_initial_state(sorted_data)
	for direction: String in ["R","U"]: sorted_state = Rules.apply_command(sorted_data,sorted_state,{"type":"move","direction":direction}).state
	check(sorted_state.collected_pickups == ["aaa","charge"], "pickup ids sorted")
	var doc: RefCounted = Document.new()
	check(doc.load_definition(d).ok and doc.load_draft(d).ok, "document import and draft")
	check(Loader.validate(doc.export_definition()).ok, "export normalized")
	check(doc.configure_power(true, 2).ok, "author resources")
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/verification/tagged-goals-baseline.json"))
	for id: String in baseline:
		var old: Dictionary = Loader.load_file((("res://tests/fixtures/chapter" + id.substr(1,2) + "_revision1/") if not id.begins_with("c01_") else "res://data/levels/") + id + ".json")
		check(old.ok and Codec.content_hash(old.definition) == baseline[id].content_hash, "old content " + id)
		check(Rules.fingerprint(Rules.build_initial_state(old.definition)) == baseline[id].initial_state_hash, "old state " + id)
	var solve: Dictionary = await Solver.new().solve(d,1000,4000)
	check(solve.status == "solved", "solver")
	var commands: Array = [{"type":"move","direction":"R"},{"type":"power_push"},{"type":"move","direction":"R"}]
	var proof: Dictionary = await Witness.new().create(d,commands)
	check(proof.status == "verified", "public witness")
	var report: Dictionary = {"level_id":d.id,"level_hash":Codec.content_hash(d),"commands":commands,"checkpoint_commands":commands.slice(0,2),"actions":3,"moves":2,"pushes":1,"checkpoint_hash":checkpoint,"theme":"原创补给搬运站：拾取、激活、重货入位"}
	var output := FileAccess.open("res://docs/power-resources-witness.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"  "))
	output.close()
	print("POWER checks=",checks," failures=",failures)
	quit(1 if failures else 0)
