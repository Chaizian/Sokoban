extends "res://tests/test_automatic_mechanisms.gd"
const Preview = preload("res://scripts/ui/command_preview.gd")
const Auto = preload("res://scripts/core/automatic_rules.gd")
func _initialize() -> void: call_deferred("run_preview")

func compare(data: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	var predictor := Preview.new()
	var before: PackedByteArray = var_to_bytes([data,state,command])
	var preview: Dictionary = predictor.inspect(data,state,command)
	var actual: Dictionary = Rules.apply_command(data,state,command)
	check(preview.accepted == actual.accepted and preview.final_state == actual.state and preview.events == actual.events,"public command full result " + str(command))
	check(var_to_bytes([data,state,command]) == before,"all inputs unchanged")
	var cached: Dictionary = predictor.inspect(data,state,command)
	check(cached == preview,"cache matches")
	cached.final_state.actors.clear(); cached.events.append({"type":"poison"}); cached.paths.clear(); cached.command.clear(); cached.consumption["poison"] = 9
	check(predictor.inspect(data,state,command) == preview,"cache deep copy isolation")
	return preview

func run_preview() -> void:
	var loaded: Dictionary = Loader.load_file("res://data/demos/automatic_mechanisms_demo.json")
	check(loaded.ok,"pure automatic demo loaded")
	var data: Dictionary = loaded.definition
	var state: Dictionary = Rules.build_initial_state(data)
	var commands: Array = [{"type":"operate","station_id":"bomb_point"}]
	for direction: String in ["R","D","L","D","D","L","L","U","R"]: commands.append({"type":"move","direction":direction})
	for command: Dictionary in commands:
		var p: Dictionary = compare(data,state,command)
		check(p.status == "ready","demo ready")
		if command.type == "operate": check(not p.consumption.is_empty(),"actual bomb inventory consumption")
		state = p.final_state
	check(state.completed,"preview demo solved")
	# 独立实例缓存覆盖计数、定义内容和命令变化。
	data = fixture(); state = Rules.build_initial_state(data)
	var predictor := Preview.new()
	var p: Dictionary = predictor.inspect(data,state,{"type":"move","direction":"R"})
	var key: String = p.fingerprint
	state.action_count += 7
	p = predictor.inspect(data,state,{"type":"move","direction":"R"})
	check(p.fingerprint != key and p.final_state.action_count == state.action_count+1,"full state invalidates")
	key = p.fingerprint; data.title += " changed"
	p = predictor.inspect(data,state,{"type":"move","direction":"R"})
	check(p.fingerprint != key,"definition content invalidates")
	key = p.fingerprint
	check(predictor.inspect(data,state,{"type":"move","direction":"D"}).fingerprint != key,"command invalidates")
	check(predictor.inspect(data,state,{"type":"wait"}).status == "unavailable","unsupported unavailable")
	data.maps[0].voxels = data.maps[0].voxels.filter(func(v: Dictionary)->bool:return v.position != [2,1,-1])
	state = Rules.build_initial_state(data)
	p = compare(data,state,{"type":"move","direction":"R"})
	check(p.status == "blocked" and not p.accepted and p.final_state == state,"danger blocked atomically")
	# 推入弹射接触格后发射，再被磁体吸回；末态无法表达往返路线。
	data = fixture(); data.actors[0].position=[2,5,0]; data.boxes[0].position=[2,4,0]; data.boxes[0]["material"]="metal"
	install(data,[feature("s","spring",[1,3,0],"R"),feature("m","magnet",[1,3,0],"R","attract")]); data.features[1]["range"]=6
	state = Rules.build_initial_state(data)
	p = compare(data,state,{"type":"move","direction":"U"})
	check(p.status=="unavailable" and p.reason=="automatic_cycle" and p.final_state==state,"resolution guard unavailable atomically")
	data=fixture(); data.boxes[0].position=[4,3,0]; data.boxes[0]["material"]="metal"
	var wood: Dictionary=data.boxes[0].duplicate(true); wood.id="wood"; wood.position=[2,3,0]; wood.material="wood"; data.boxes.append(wood)
	var wood_goal: Dictionary=data.goals[0].duplicate(true); wood_goal.id="wood_goal"; wood_goal.position=[8,6,0]; data.goals.append(wood_goal)
	data.actors[0].position=[2,2,0]; install(data,[feature("m","magnet",[1,3,0],"R","attract")])
	state=Rules.build_initial_state(data); p=compare(data,state,{"type":"move","direction":"D"})
	check(p.accepted and p.paths.any(func(e: Dictionary)->bool:return e.type=="box_moved" and e.from.x>e.to.x),"magnetic return path retained")
	p=compare(data,p.final_state,{"type":"move","direction":"U"})
	check(p.final_state.boxes.box_1==Vector3i(2,3,0),"magnet resumes after actor leaves")
	# 双槽胶→弹射→拆胶完整事务。
	data = fixture(); data.actors[0].position=[2,5,0]; data.boxes[0].position=[3,3,0]
	var second: Dictionary = data.boxes[0].duplicate(true); second.id="box_2"; second.position=[2,4,0]; data.boxes.append(second)
	var goal: Dictionary = data.goals[0].duplicate(true); goal.id="goal_2"; goal.position=[8,6,0]; data.goals.append(goal)
	var spring: Dictionary = feature("s","spring",[1,3,0],"R"); spring.range=4
	install(data,[feature("g","glue",[3,2,0],"D","bond"),spring,feature("d","glue",[6,4,0],"U","split")])
	state = Rules.build_initial_state(data); p=compare(data,state,{"type":"move","direction":"U"})
	check(p.accepted and p.final_state.automatic_consumed==["d","g"] and p.final_state.glue_groups.is_empty(),"bond launch split")
	check(p.paths.any(func(e: Dictionary)->bool:return e.type=="box_launched"),"spring segments retained")
	# 多磁体同箱竞争可视化，query不提交。
	data=fixture(); data.boxes[0].position=[4,2,0]; data.boxes[0]["material"]="metal"
	install(data,[feature("m1","magnet",[1,2,0],"R","attract"),feature("m2","magnet",[7,2,0],"L","attract")])
	state=Rules.build_initial_state(data)
	var snapshot: PackedByteArray=var_to_bytes([data,state])
	var intents: Dictionary=Auto.magnetic_intents(data,state)
	check(intents.box_1.size()==2 and intents.box_1[0].feature_id=="m1" and intents.box_1[1].feature_id=="m2","both competing magnets exposed")
	check(intents.box_1[0].to==Vector3i(3,2,0) and intents.box_1[1].to==Vector3i(5,2,0) and intents.box_1[0].distance==3,"opposite intents exact")
	check(var_to_bytes([data,state])==snapshot,"query read only")
	intents.box_1.clear()
	check(Auto.magnetic_intents(data,state).box_1.size()==2,"query result isolated")
	p=compare(data,state,{"type":"move","direction":"D"})
	check(p.final_state.boxes.box_1==Vector3i(4,2,0),"competition still cancels")
	# 所有现有fixture的公共命令均沿同一入口，包含元素及重力。
	for file: String in ["res://tests/fixtures/chapter04_revision2/c04_01.json","res://data/levels/c04_01.json","res://data/levels/c04_02.json","res://data/levels/c04_03.json","res://tests/fixtures/chapter04_revision2/c04_02.json","res://tests/fixtures/chapter04_revision2/c04_03.json"]:
		if not FileAccess.file_exists(file): continue
		loaded=Loader.load_file(file); check(loaded.ok,"fixture loaded " + file)
		if not loaded.ok: continue
		state=Rules.build_initial_state(loaded.definition)
		for direction: String in ["U","D","L","R"]: compare(loaded.definition,state,{"type":"move","direction":direction})
		var proof_path: String = file.replace(".json","-witness.json")
		if file.begins_with("res://data/levels/"): proof_path=file.replace("data/levels/","docs/chapter04/").replace(".json","-witness.json")
		if FileAccess.file_exists(proof_path):
			var proof: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(proof_path))
			for command: Dictionary in proof.commands:
				p=compare(loaded.definition,state,command)
				check(p.accepted,"witness accepted " + file)
				state=p.final_state
			check(state.completed,"witness final completion " + file)
	# 预测不触碰Session的历史；在真实游玩历史已有一步时查询。
	var session := GameSession.new()
	session.configure(fixture()); session.perform({"type":"move","direction":"R"})
	var session_before: Dictionary=session.state.duplicate(true)
	predictor.inspect(session.definition,session.state,{"type":"move","direction":"D"})
	check(session.state==session_before and session.undo() and session.state==Rules.build_initial_state(session.definition),"authoritative session history unchanged")
	print("COMMAND_PREVIEW checks=",checks," failures=",failures)
	quit(1 if failures else 0)
