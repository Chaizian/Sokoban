extends SceneTree
const Doc = preload("res://scripts/editor/editor_document.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
var checks: int = 0
func check(value: bool, message: String) -> void:
	checks += 1
	if not value: failures += 1; push_error(message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var doc := Doc.new()
	doc.new_level()
	var data: Dictionary = doc.definition
	check(Loader.validate(data).ok,"default auto valid")
	var session := GameSession.new()
	session.configure(data)
	check(session.state.action_count == 0,"zero initial actions")
	check(session.perform({"type":"move","direction":"R"}).accepted,"public move")
	check(session.undo(),"undo")
	check(session.state == Rules.build_initial_state(data),"complete undo initial")
	check(not session.perform({"type":"spring","direction":"R"}).accepted,"no active spring")
	var demo: Dictionary = Loader.load_file("res://data/demos/automatic_mechanisms_demo.json")
	check(demo.ok,"demo loader " + str(demo.errors))
	if demo.ok:
		session.configure(demo.definition)
		check(session.state.boxes.box_a == Vector3i(4,5,0),"initial bonded launch split and magnet")
		check(session.state.automatic_consumed.size() == 2 and session.state.glue_groups.is_empty(),"one-shot split")
		var sequence: Array = [{"type":"operate","station_id":"bomb_point"}]
		for direction: String in ["R","D","L","D","D","L","L","U","R"]: sequence.append({"type":"move","direction":direction})
		for command: Dictionary in sequence:
			var result: Dictionary = session.perform(command)
			check(result.accepted,"demo command " + str(command) + " " + result.reason)
		check(session.state.completed,"demo solved")
		print("AUTO_DEMO_COMMANDS=", JSON.stringify(sequence))
		while session.undo(): pass
		check(session.state == Rules.build_initial_state(demo.definition),"demo full undo")
	var candidate: Dictionary = Loader.load_file("res://data/demos/chapter04_magnetic_attraction_candidate.json")
	print("CANDIDATE_LOADER=",candidate.ok," ",candidate.errors)
	test_mechanisms()
	await test_transactions()
	test_safety_resources()
	test_runtime_chains()
	test_review_regressions()
	print("AUTO checks=",checks," failures=", failures)
	quit(1 if failures else 0)

func fixture() -> Dictionary:
	var doc := Doc.new()
	doc.new_level(12,9)
	return doc.definition
func feature(id: String,kind: String,pos: Array,direction: String,mode: String = "") -> Dictionary:
	var result: Dictionary = {"id":id,"kind":kind,"map_id":"main","position":pos,"direction":direction}
	if kind == "spring": result.merge({"range":2,"capacity":2})
	else: result["mode"] = mode
	return result
func install(data: Dictionary, features: Array) -> void:
	data.features = features
	data.required_features = ["voxel_grid","voxel_height"]
	for kind: String in ["spring","glue","magnet"]:
		if features.any(func(f: Dictionary) -> bool: return f.kind == kind): data.required_features.append({"spring":"spring_walls","glue":"glue_boxes","magnet":"magnetic_tools"}[kind])
	data.required_features.append_array(["contextual_climbing","automatic_mechanisms"])
	for f: Dictionary in features: data.maps[0].voxels.append({"position":f.position,"kind":"wall"})
func test_mechanisms() -> void:
	var data: Dictionary = fixture()
	data.boxes[0].position = [2,2,0]
	install(data,[feature("s","spring",[1,2,0],"R")])
	var checked: Dictionary = Loader.validate(data)
	check(checked.ok,"spring fixture")
	var initial: Dictionary = Rules.build_initial_state(data)
	check(initial.boxes.box_1 == Vector3i(4,2,0),"spring contact launch")
	data.maps[0].voxels.append({"position":[3,2,0],"kind":"wall"})
	initial = Rules.build_initial_state(data)
	check(initial.boxes.box_1 == Vector3i(2,2,0),"spring blocked stays armed")
	initial.cell_overrides.main[Vector3i(3,2,0)] = "air"
	var resolved: Dictionary = load("res://scripts/core/automatic_rules.gd").resolve(data,initial)
	check(resolved.ok and resolved.state.boxes.box_1 == Vector3i(4,2,0),"unblock retriggers")
	data = fixture()
	data.boxes[0].position = [2,2,0]
	install(data,[feature("s1","spring",[1,2,0],"R"),feature("s2","spring",[5,2,0],"L")])
	check(not Loader.validate(data).ok,"initial spring cycle rejected")
	data = fixture()
	data.boxes[0].position = [4,2,0]
	data.boxes[0]["material"] = "metal"
	install(data,[feature("m","magnet",[1,2,0],"R","attract")])
	initial = Rules.build_initial_state(data)
	check(initial.boxes.box_1 == Vector3i(2,2,0),"continuous magnet settles to face")
	data.features[0]["range"] = 4
	data.boxes[0].position = [5,2,0]
	check(Loader.validate(data).ok and Rules.build_initial_state(data).boxes.box_1 == Vector3i(2,2,0),"range4")
	data.features[0].mode = 7
	check(not Loader.validate(data).ok,"typed mode reject")
	data = fixture()
	data.maps[0].voxels = data.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [2,1,-1])
	initial = Rules.build_initial_state(data)
	var rejected: Dictionary = Rules.apply_command(data,initial,{"type":"move","direction":"R"})
	check(not rejected.accepted and rejected.state == initial,"pit atomic reject")

func test_transactions() -> void:
	var session := GameSession.new()
	var data: Dictionary = fixture()
	data.actors[0].position = [2,4,0]
	data.boxes[0].position = [2,3,0]
	install(data,[feature("s","spring",[1,2,0],"R")])
	session.configure(data)
	var start: Dictionary = session.state.duplicate(true)
	check(session.perform({"type":"move","direction":"U"}).accepted and session.state.boxes.box_1 == Vector3i(4,2,0),"push into contact fires")
	check(session.state.action_count == 1 and session.state.push_count == 1,"automatic motion free")
	check(session.undo() and session.state == start,"launch full undo")
	var limited: Dictionary = load("res://scripts/core/automatic_rules.gd").apply_command(data,start,{"type":"move","direction":"U"},1)
	check(not limited.accepted and limited.reason == "automatic_budget" and limited.state == start,"actual budget rolls whole command back")
	# 双槽在玩家把第二箱推入时才连接。
	data = fixture()
	data.actors[0].position = [2,5,0]
	data.boxes[0].position = [2,2,0]
	var second: Dictionary = data.boxes[0].duplicate(true)
	second.id = "box_2"; second.position = [2,4,0]
	data.boxes.append(second)
	var goal: Dictionary = data.goals[0].duplicate(true)
	goal.id = "goal_2"; goal.position = [8,6,0]
	data.goals.append(goal)
	install(data,[feature("g","glue",[1,2,0],"R","bond")])
	session.configure(data)
	start = session.state.duplicate(true)
	check(session.perform({"type":"move","direction":"U"}).accepted and session.state.glue_groups.size() == 1,"action fills bond slots")
	check(session.state.automatic_consumed == ["g"],"bond consumed once")
	check(session.undo() and session.state == start,"bond consumption undo")
	# 两磁场同箱取消；无支撑路径不跨越。
	data = fixture()
	data.boxes[0].position = [4,2,0]; data.boxes[0]["material"] = "metal"
	install(data,[feature("m1","magnet",[1,2,0],"R","attract"),feature("m2","magnet",[7,2,0],"L","attract")])
	var initial: Dictionary = Rules.build_initial_state(data)
	check(initial.boxes.box_1 == Vector3i(4,2,0),"equal magnetic competition cancels")
	data.features.pop_back()
	data.maps[0].voxels = data.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [3,2,-1])
	check(Rules.build_initial_state(data).boxes.box_1 == Vector3i(4,2,0),"magnet cannot cross unsupported gap")
	# 两弹簧同时发往同一落点：取消两次，不重叠。
	data = fixture()
	data.boxes[0].position = [2,3,0]
	second = data.boxes[0].duplicate(true); second.id = "box_2"; second.position = [6,3,0]; data.boxes.append(second)
	goal = data.goals[0].duplicate(true); goal.id = "goal_2"; goal.position = [8,6,0]; data.goals.append(goal)
	install(data,[feature("s1","spring",[1,3,0],"R"),feature("s2","spring",[7,3,0],"L")])
	initial = Rules.build_initial_state(data)
	check(initial.boxes.box_1 == Vector3i(2,3,0) and initial.boxes.box_2 == Vector3i(6,3,0),"spring destination collision cancels")
	# 同箱胶面争用不依赖JSON顺序。
	data.features = [feature("g1","glue",[1,3,0],"R","bond"),feature("g2","glue",[3,4,0],"U","bond")]
	data.required_features = ["voxel_grid","voxel_height","glue_boxes","contextual_climbing","automatic_mechanisms"]
	data.boxes[0].position = [2,3,0]; data.boxes[1].position = [3,3,0]
	data.features[0].direction = "D"; data.features[0].position = [3,2,0]
	initial = Rules.build_initial_state(data)
	data.features.reverse()
	check(Rules.build_initial_state(data) == initial,"glue feature order invariant")
	# 公共见证覆盖完整演示。
	var demo: Dictionary = Loader.load_file("res://data/demos/automatic_mechanisms_demo.json")
	var commands: Array = [{"type":"operate","station_id":"bomb_point"}]
	for direction: String in ["R","D","L","D","D","L","L","U","R"]: commands.append({"type":"move","direction":direction})
	var proof: Dictionary = await load("res://scripts/editor/solution_witness.gd").new().create(demo.definition,commands,10000)
	check(proof.status == "verified","public witness verified")
	if proof.status == "verified":
		var file := FileAccess.open("user://automatic_witness.json",FileAccess.WRITE)
		file.store_string(JSON.stringify(proof.witness)); file.close()
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://automatic_witness.json"))
		var verified: Dictionary = await load("res://scripts/editor/solution_witness.gd").new().verify(demo.definition,saved,10000)
		check(verified.status == "verified","disk witness replay")

func test_safety_resources() -> void:
	var data: Dictionary = fixture()
	data.boxes[0].position = [2,1,0]; data.boxes[0].weight = 2
	data.actors[0].abilities = ["power_push"]
	data.initial_inventory.actor_1.power_charge = 1
	data.required_features = ["voxel_grid","voxel_height","weighted_boxes","power_resources","contextual_climbing","automatic_mechanisms"]
	var session := GameSession.new()
	session.configure(data)
	var before: Dictionary = session.state.duplicate(true)
	var pushed: Dictionary = session.perform({"type":"move","direction":"R"})
	check(pushed.accepted and session.state.inventory.actor_1.power_charge == 0 and session.state.item_use_count == 1 and session.state.action_count == 1,"heavy push auto consumes exactly one")
	check(session.undo() and session.state == before,"heavy charge undo")
	data.maps[0].voxels.append({"position":[3,1,0],"kind":"wall"})
	session.configure(data)
	check(session.perform({"type":"move","direction":"R"}).accepted and not session.state.power_boost.actor_1 and session.state.inventory.actor_1.power_charge == 1,"climb leaves no free temporary boost")
	# 无底危险引爆：整个动作与炸弹资源均退回。
	data = fixture()
	data.actors[0].position = [3,3,0]
	data.boxes[0].position = [4,3,1]
	data.maps[0].voxels = data.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [4,3,-1])
	data.maps[0].voxels.append({"position":[4,3,0],"kind":"breakable"})
	data.required_features = ["voxel_grid","voxel_height","voxel_collapse","contextual_climbing","automatic_mechanisms"]
	data.initial_inventory.actor_1.wall_bomb = 1
	data.stations = [{"id":"bomb","map_id":"main","position":[3,3,0],"action":"wall_bomb","target_position":[4,3,0]}]
	session.configure(data)
	before = session.state.duplicate(true)
	var unsafe: Dictionary = session.perform({"type":"operate","station_id":"bomb"})
	check(not unsafe.accepted and session.state == before and session.commands.is_empty(),"unsafe bomb rejects with resources intact")
	# 水冷前后：岩浆危险拒绝，冷却后可安全进入。
	data = fixture()
	data.required_features = ["voxel_grid","voxel_height","water_elements","contextual_climbing","automatic_mechanisms"]
	for voxel: Dictionary in data.maps[0].voxels:
		if voxel.position == [2,1,-1]: voxel.kind = "lava"
	session.configure(data)
	before = session.state.duplicate(true)
	check(not session.perform({"type":"move","direction":"R"}).accepted and session.state == before,"lava entry atomic reject")
	data.boxes[0].position = [2,1,0]; data.boxes[0]["element"] = "water"
	session.configure(data)
	check(session.perform({"type":"move","direction":"R"}).accepted,"water cooled support enter safe")
	# 初态失败须被Loader拒绝。
	data.actors[0].position = [2,1,0]; data.boxes[0].erase("element"); data.boxes[0].position = [4,4,0]
	check(not Loader.validate(data).ok,"unsafe initial state cannot publish")

func test_runtime_chains() -> void:
	var data: Dictionary = fixture()
	data.boxes[0].position = [4,3,0]; data.boxes[0]["material"] = "metal"
	var blocker: Dictionary = data.boxes[0].duplicate(true); blocker.id = "wood"; blocker.position = [2,3,0]; blocker.material = "wood"; data.boxes.append(blocker)
	var goal: Dictionary = data.goals[0].duplicate(true); goal.id = "goal_2"; goal.position = [8,6,0]; data.goals.append(goal)
	data.actors[0].position = [2,2,0]
	install(data,[feature("m","magnet",[1,3,0],"R","attract")])
	var session := GameSession.new()
	session.configure(data)
	var initial: Dictionary = session.state.duplicate(true)
	check(initial.boxes.box_1 == Vector3i(4,3,0),"wood blocks field")
	check(session.perform({"type":"move","direction":"D"}).accepted and session.state.boxes.box_1 == Vector3i(3,3,0),"moving wood clears continuous field until actor blocks")
	check(session.perform({"type":"move","direction":"U"}).accepted and session.state.boxes.box_1 == Vector3i(2,3,0),"field resumes when actor leaves ray")
	check(session.undo() and session.undo() and session.state == initial,"magnet displacement undo")
	# 独立impact弹射的破坏必须合并，不能整表互相覆盖。
	data = fixture()
	data.boxes[0].position = [2,2,0]
	blocker = data.boxes[0].duplicate(true); blocker.id = "box_2"; blocker.position = [2,5,0]; data.boxes.append(blocker)
	goal = data.goals[0].duplicate(true); goal.id = "goal_2"; goal.position = [8,6,0]; data.goals.append(goal)
	install(data,[feature("s1","spring",[1,2,0],"R"),feature("s2","spring",[1,5,0],"R")])
	data.required_features.insert(2,"voxel_collapse")
	data.required_features.insert(4,"impact_breaking")
	for y: int in [2,5]: data.maps[0].voxels.append({"position":[3,y,0],"kind":"breakable"})
	initial = Rules.build_initial_state(data)
	check(initial.cell_overrides.main.get(Vector3i(3,2,0)) == "air" and initial.cell_overrides.main.get(Vector3i(3,5,0)) == "air","parallel impact breaks both preserved")
	# 真正公共磁盘恢复槽：保存、重新读盘、公共重放、撤销回归。
	var demo: Dictionary = Loader.load_file("res://data/demos/automatic_mechanisms_demo.json").definition
	session.configure(demo)
	check(session.perform({"type":"operate","station_id":"bomb_point"}).accepted,"resume setup")
	var path: String = "user://auto_resume_" + str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	var store = load("res://scripts/services/campaign_store.gd").new(path)
	store.entries.append({"id":demo.id,"definition":demo})
	check(store.save_session(0,session).ok,"save automatic resume")
	var disk: Dictionary = store._read_local("resume")
	check(disk.ok,"read resume disk")
	var restored: Dictionary = store._replay(disk.data,false)
	check(restored.ok and restored.session.state == session.state,"disk replay whole auto state")
	if restored.ok: check(restored.session.undo() and restored.session.state == Rules.build_initial_state(demo),"restored undo to normalized initial")

func test_review_regressions() -> void:
	var data: Dictionary = fixture()
	data.actors[0].position = [3,4,1]
	data.boxes[0].position = [3,4,0]
	data.boxes[0]["material"] = "metal"
	var box: Dictionary = data.boxes[0].duplicate(true)
	box.id = "box_b"; box.position = [2,5,0]; data.boxes.append(box)
	var goal: Dictionary = data.goals[0].duplicate(true)
	goal.id = "goal_b"; goal.position = [8,6,0]; data.goals.append(goal)
	install(data,[feature("m1","magnet",[1,4,0],"R","attract"),feature("m2","magnet",[2,3,0],"D","attract")])
	var initial: Dictionary = Rules.build_initial_state(data)
	check(not initial.has("initial_error"),"loaded-box competing magnets valid initial")
	check(initial.boxes.box_1 == Vector3i(3,4,0) and initial.boxes.box_b == Vector3i(2,4,0),"magnet only submits validated intents no overlap")
	data = fixture()
	data.required_features = ["voxel_grid","voxel_height","weighted_boxes","power_resources","contextual_climbing","automatic_mechanisms"]
	data.initial_inventory.actor_1.power_charge = 0
	data.pickups = [{"id":"charge","map_id":"main","position":[2,1,0],"item":"power_charge","amount":1}]
	check(Loader.validate(data).ok,"auto pickup fixture valid")
	var session := GameSession.new()
	session.configure(data)
	initial = session.state.duplicate(true)
	var collected: Dictionary = session.perform({"type":"move","direction":"R"})
	check(collected.accepted and session.state.inventory.actor_1.power_charge == 1 and session.state.collected_pickups == ["charge"],"auto final position collects pickup")
	check(session.undo() and session.state == initial,"auto pickup whole transaction undo")
