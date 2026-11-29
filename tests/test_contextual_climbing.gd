extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Document = preload("res://scripts/editor/editor_document.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
const Controls = preload("res://scripts/ui/context_controls.gd")
var failures: int = 0
var checks: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
func move(d: Dictionary, s: Dictionary, direction: String = "R") -> Dictionary:
	return Rules.apply_command(d,s,{"type":"move","direction":direction})
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	var loaded: Dictionary = Loader.load_file("res://data/demos/contextual_climbing_demo.json")
	check(loaded.ok,"demo validates")
	if not loaded.ok:
		print(loaded.errors)
		quit(1)
		return
	var d: Dictionary = loaded.definition
	var session := Session.new()
	session.configure(d)
	var initial: String = Rules.fingerprint(session.state)
	var commands: Array = []
	for direction: String in ["R","R","D","R","U","R","D","L","L","U"]:
		commands.append({"type":"move","direction":direction})
		var result: Dictionary = session.perform(commands.back())
		check(result.accepted and not session.state.failed,"demo step " + str(commands.size()))
		if commands.size() == 2:
			check(session.state.actors.player == Vector3i(3,3,1) and session.state.boxes.crate == Vector3i(3,3,0),"checkpoint position")
			check(session.state.move_count == 2 and session.state.push_count == 1 and session.state.action_count == 2,"checkpoint counts")
		if commands.size() == 5: check(session.state.actors.player == Vector3i(4,3,1),"wall ladder ascends")
	check(session.state.completed,"demo completed")
	for i: int in range(commands.size()): check(session.undo(),"undo step")
	check(Rules.fingerprint(session.state) == initial,"full undo fingerprint")
	var s: Dictionary = Rules.build_initial_state(d)
	check(not Rules.apply_command(d,s,{"type":"climb","direction":"R"}).accepted,"no explicit bypass")
	check(Controls.interactions(d,s).is_empty(),"no E climbing")
	var pushed: Dictionary = move(d,s).state
	var climbed: Dictionary = move(d,pushed)
	check(climbed.accepted and climbed.state.push_count == 1,"fixed wall climbs")
	check(not move(d,climbed.state,"U").accepted or not move(d,climbed.state,"U").state.failed,"normal descent")
	var blocked: Dictionary = d.duplicate(true)
	blocked.maps[0].voxels.append({"position":[3,3,1],"kind":"stone"})
	check(not move(blocked,pushed).accepted,"occupied box top")
	blocked = d.duplicate(true)
	blocked.maps[0].voxels.append({"position":[2,3,1],"kind":"stone"})
	check(not move(blocked,pushed).accepted,"head clearance")
	for kind: String in ["wall","stone","breakable","frost","glacier","lava","pond","air"]:
		blocked = d.duplicate(true)
		for v: Dictionary in blocked.maps[0].voxels:
			if Vector3i(v.position[0],v.position[1],v.position[2]) == Vector3i(4,3,0): v.kind = kind
		var trial: Dictionary = move(blocked,pushed)
		if kind in ["wall","stone","breakable","frost","glacier"]: check(trial.accepted and trial.state.actors.player.z == 1,"fixed whitelist " + kind)
		elif kind == "air": check(trial.accepted and trial.state.push_count == 2,"air pushes")
		else: check(not trial.accepted,"hazard cannot trigger " + kind)
	blocked = d.duplicate(true)
	blocked.maps[0].voxels = blocked.maps[0].voxels.filter(func(v: Dictionary) -> bool: return Vector3i(v.position[0],v.position[1],v.position[2]) != Vector3i(4,3,0))
	blocked.required_features.insert(2,"weighted_boxes")
	blocked.boxes[0].weight = 2
	check(not move(blocked,s).accepted,"strength failure no climb")
	blocked.boxes[0].weight = 1
	var occupied: Dictionary = pushed.duplicate(true)
	occupied.actors["other"] = Vector3i(4,3,0)
	check(not move(blocked,occupied).accepted,"actor obstruction no climb")
	blocked = d.duplicate(true)
	blocked.maps[0].bounds.width = 4
	check(not move(blocked,pushed).accepted,"out of bounds no climb")
	var wall_state: Dictionary = s.duplicate(true)
	wall_state.actors.player = Vector3i(4,4,0)
	check(move(d,wall_state,"U").accepted,"ladder direction")
	blocked = d.duplicate(true)
	blocked.ladders = []
	check(not move(blocked,wall_state,"U").accepted,"unmarked wall forbidden")
	wall_state.actors.player = Vector3i(4,3,1)
	check(not move(d,wall_state,"U").accepted,"unmarked adjacent wall top forbidden")
	for field: String in ["missing","direction","position","duplicate","map"]:
		blocked = d.duplicate(true)
		match field:
			"missing": blocked.erase("ladders")
			"direction": blocked.ladders[0].direction = "X"
			"position": blocked.ladders[0].position = [3,3,0]
			"duplicate": blocked.ladders.append(blocked.ladders[0].duplicate(true))
			"map": blocked.ladders[0].map_id = "bad"
		check(not Loader.validate(blocked).ok,"strict ladder " + field)
	# 顶面出生会访问梯面授权；非法外部数据必须返回错误而非脚本异常。
	for invalid_ladders: Variant in [null, 7, {}, [null], [{"id":"broken"}]]:
		blocked = d.duplicate(true)
		blocked.actors[0].position = [4,3,1]
		blocked.ladders = invalid_ladders
		var rejected_ladders: Dictionary = Loader.validate(blocked)
		check(rejected_ladders.has("ok") and not rejected_ladders.ok and not rejected_ladders.get("errors", []).is_empty(), "invalid ladder data returns structured rejection")
	var doc := Document.new()
	doc.new_level(9,7,false, false, false)
	check(not doc.definition.required_features.has("contextual_climbing"),"legacy new_level opt out")
	doc.new_level(9, 7, true, false, false)
	check(doc.definition.required_features.back() == "contextual_climbing","new default")
	check(doc.load_definition(d).ok,"editor imports")
	check(Codec.content_hash(doc.export_definition()) == Codec.content_hash(d),"editor semantic hash")
	check(doc.load_draft(JSON.parse_string(JSON.stringify(doc.export_definition()))).ok,"draft roundtrip")
	check(doc.place(Vector3i(4,3,0),"ladder","L").ok,"ladder paint")
	check(doc.definition.ladders[0].direction == "L","paint direction")
	check(doc.undo() and doc.definition.ladders[0].direction == "U","ladder undo")
	check(doc.redo() and doc.definition.ladders[0].direction == "L","ladder redo")
	check(not doc.place(Vector3i(2,2,0),"ladder").ok,"requires wall")
	check(doc.place(Vector3i(4,3,0),"air").ok and doc.export_definition().ladders.is_empty(),"erase ladder and wall")
	# 胶、其他箱子和动态落石均不能单独触发登箱；真正固定挡块仍可作垫脚。
	blocked = d.duplicate(true)
	blocked.maps[0].voxels = blocked.maps[0].voxels.filter(func(v: Dictionary) -> bool: return Vector3i(v.position[0],v.position[1],v.position[2]) != Vector3i(4,3,0))
	var grouped: Dictionary = pushed.duplicate(true)
	grouped["glue_groups"] = {"bond":{"members":["crate"],"anchor":"anchor"}}
	check(not move(blocked,grouped).accepted,"glue alone no climbing")
	check(move(d,grouped).accepted and move(d,grouped).state.actors.player.z == 1,"fixed blocker allows glued box climbing")
	var cargo: Dictionary = pushed.duplicate(true)
	cargo.boxes["other"] = Vector3i(4,3,0)
	check(not move(blocked,cargo).accepted,"other box cannot trigger")
	cargo = pushed.duplicate(true)
	cargo["rocks"] = {"rock":Vector3i(4,3,0)}
	check(not move(blocked,cargo).accepted,"dynamic rock cannot trigger")
	blocked = d.duplicate(true)
	blocked.required_features.insert(2,"power_resources")
	blocked.actors[0].abilities = ["power_push"]
	var boosted: Dictionary = Rules.build_initial_state(blocked)
	boosted.power_boost.player = true
	boosted = move(blocked,boosted).state
	var boost_climb: Dictionary = move(blocked,boosted)
	check(boost_climb.accepted and boost_climb.state.power_boost.player,"climbing preserves active boost")
	var old: Dictionary = d.duplicate(true)
	old.required_features.erase("contextual_climbing")
	old.erase("ladders")
	check(Loader.validate(old).ok,"old definition valid")
	check(not move(old,pushed).accepted,"old move cannot climb box")
	check(Rules.apply_command(old,pushed,{"type":"climb","direction":"R"}).accepted,"old explicit climb preserved")
	var changed: Dictionary = d.duplicate(true)
	changed.ladders[0].direction = "L"
	check(Codec.content_hash(changed) != Codec.content_hash(d),"ladder direction affects identity")
	var store_path: String = "user://contextual_core_" + str(OS.get_process_id())
	var store: RefCounted = load("res://scripts/services/campaign_store.gd").new(store_path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(store_path))
	store.entries.assign([{"id":d.id,"definition":d}])
	session.restart()
	session.perform({"type":"move","direction":"R"})
	session.perform({"type":"move","direction":"R"})
	var saved_hash: String = Rules.fingerprint(session.state)
	print("CHECKPOINT_2 ", saved_hash, " level_hash=", Codec.content_hash(d))
	check(store.save_session(0,session).ok,"save on box top")
	var reread: RefCounted = load("res://scripts/services/campaign_store.gd").new(store_path)
	reread.entries.assign(store.entries)
	reread._resume = reread._read_local("resume").data
	var restored: Dictionary = reread.restore_session()
	check(restored.ok,"restore saved contextual commands")
	if restored.ok:
		check(Rules.fingerprint(restored.session.state) == saved_hash,"restore full hash")
		check(restored.session.undo() and restored.session.state.actors.player == Vector3i(2,3,0),"restored undo")
	var proof: Dictionary = await Witness.new().create(d,commands)
	check(proof.status == "verified","full witness")
	var solve: Dictionary = await Solver.new().solve(d,10000,3000)
	print("SOLVER ",solve)
	check(solve.status == "solved","shared solver")
	print("CONTEXTUAL checks=",checks," failures=",failures)
	quit(1 if failures else 0)
