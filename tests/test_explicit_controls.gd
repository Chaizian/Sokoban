extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Doc = preload("res://scripts/editor/editor_document.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
const Space = preload("res://scripts/core/cell_space.gd")
var failures: int = 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",label)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	var loaded: Dictionary = Loader.load_file("res://data/demos/explicit_controls_demo.json")
	check(loaded.ok,"demo validates " + str(loaded.errors))
	if not loaded.ok: quit(1); return
	var d: Dictionary = loaded.definition
	var session := Session.new()
	session.configure(d)
	var start: String = Rules.fingerprint(session.state)
	check(not session.perform({"type":"wall_bomb","direction":"R"}).accepted,"direct bypass rejected")
	check(not session.perform({"type":"operate","station_id":"missing"}).accepted,"missing station rejected")
	check(Rules.fingerprint(session.state)==start,"reject atomic")
	var commands: Array = [{"type":"operate","station_id":"detonator"},{"type":"move","direction":"R"},{"type":"move","direction":"R"}]
	for command: Dictionary in commands: check(session.perform(command).accepted,"demo step " + str(command))
	check(session.state.completed and session.commands==commands,"complete original operate history")
	print("EXPLICIT REPORT ",JSON.stringify({"commands":commands,"checkpoint":start,"final_state_hash":Rules.fingerprint(session.state),"actions":session.state.action_count,"moves":session.state.move_count,"pushes":session.state.push_count}))
	for i: int in range(3): check(session.undo(),"undo")
	check(Rules.fingerprint(session.state)==start,"full undo")
	session.perform(commands[0])
	var store_path: String = "user://explicit_core_" + str(OS.get_process_id())
	var store: RefCounted = load("res://scripts/services/campaign_store.gd").new(store_path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(store_path))
	store.entries.assign([{"id":d.id,"definition":d}])
	check(store.save_session(0,session).ok,"disk save operate")
	var reread: RefCounted = load("res://scripts/services/campaign_store.gd").new(store_path)
	reread.entries.assign(store.entries)
	reread._resume = reread._read_local("resume").data
	var restored: Dictionary = reread.restore_session()
	check(restored.ok,"disk restore operate")
	if restored.ok:
		check(Rules.fingerprint(restored.session.state)==Rules.fingerprint(session.state),"restore complete fingerprint")
		check(restored.session.undo() and Rules.fingerprint(restored.session.state)==start,"restore undo")
	var witness: Dictionary = await Witness.new().create(d,commands)
	check(witness.status=="verified","witness")
	var solved: Dictionary = await Solver.new().solve(d)
	check(solved.status=="solved","solver operate")
	var doc := Doc.new()
	doc.new_level(9, 7, true, true, false)
	check(doc.definition.required_features.back()=="explicit_controls" and doc.definition.stations==[],"new default")
	doc.new_level(9,7,false, true, false)
	check(not doc.definition.has("stations"),"old false preserved")
	check(doc.load_definition(d).ok,"editor load")
	check(doc.load_draft(JSON.parse_string(JSON.stringify(d))).ok,"draft JSON")
	for bad: Variant in [null,1,{},[null],[{"id":"bad"}]]:
		var broken: Dictionary = d.duplicate(true)
		broken.stations = bad
		check(not Loader.validate(broken).ok,"structured bad station")
	for invalid_action: Variant in [7, null, true, [], {}]:
		var broken: Dictionary = d.duplicate(true)
		broken.stations[0].action = invalid_action
		check(not Loader.validate(broken).ok,"invalid station action type rejected")
	for action: String in ["spring","glue","magnet","power_push"]:
		var old: Dictionary = Loader.load_file("res://data/demos/" + ("power_resources" if action=="power_push" else action) + "_demo.json").definition
		var found: bool = false
		for direction: String in ["R","D","L","U"]:
			var candidate: Dictionary = old.duplicate(true)
			var station: Dictionary = {"id":"operation","map_id":candidate.root_map_id,"action":action}
			if action=="power_push":
				candidate.initial_inventory[candidate.active_actor_id].power_charge = 1
				station.position = candidate.actors[0].position
			else:
				var feature: Dictionary = candidate.features.filter(func(f: Dictionary) -> bool: return f.kind==action)[0]
				var at: Vector3i = Space.from_array(feature.position)-Space.DIRECTIONS[direction]
				candidate.actors[0].position=[at.x,at.y,at.z]
				station.position=candidate.actors[0].position
				station.target_id=feature.id
			var before: Dictionary = Rules.build_initial_state(candidate)
			var original: Dictionary = Rules.apply_command(candidate,before,{"type":"power_push"} if action=="power_push" else {"type":action,"direction":direction})
			if not original.accepted: continue
			candidate.required_features.append_array(["contextual_climbing","explicit_controls"])
			candidate.ladders=[]
			candidate.stations=[station]
			var valid: Dictionary = Loader.validate(candidate)
			if not valid.ok: continue
			var result: Dictionary = Rules.apply_command(candidate,Rules.build_initial_state(candidate),{"type":"operate","station_id":"operation"})
			check(result.accepted,"action " + action)
			if result.accepted:
				result.state.erase("level_hash")
				original.state.erase("level_hash")
				check(Rules.fingerprint(result.state)==Rules.fingerprint(original.state),"same transaction " + action)
			found=true
			break
		check(found,"fixture " + action)
	print("EXPLICIT failures=",failures)
	quit(1 if failures else 0)
