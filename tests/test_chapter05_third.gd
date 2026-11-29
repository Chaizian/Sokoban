extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Automatic = preload("res://scripts/core/automatic_rules.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
var session := Session.new()
var commands: Array = []
func _initialize() -> void:
	var loaded: Dictionary = Loader.load_file("res://data/levels/c05_03.json")
	check(loaded.ok, "Loader " + str(loaded.get("errors", [])))
	if not loaded.ok: quit(1); return
	session.configure(loaded.definition)
	if OS.get_cmdline_user_args().has("--plan"):
		navigate(Vector3i(3,1,1)); moves("D")
		navigate(Vector3i(3,6,1)); moves("U")
		navigate(Vector3i(10,7,0)); moves("U")
		navigate(Vector3i(6,3,1)); moves("RR")
		navigate(Vector3i(9,2,0)); moves("DDD")
		navigate(Vector3i(7,3,1)); moves("D")
		navigate(Vector3i(10,3,0)); moves("U")
		navigate(Vector3i(10,4,0)); moves("DD")
		check(session.state.completed,"planned complete")
		if failures == 0:
			var file := FileAccess.open("res://docs/chapter05/c05_03-witness.json",FileAccess.WRITE)
			file.store_string(JSON.stringify({"commands":commands,"actions":session.state.action_count,"moves":session.state.move_count,"pushes":session.state.push_count,"optimal":false},"  ")+"\n")
			file.close()
	else:
		verify()
	print("CHAPTER05_THIRD: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("C05-03 FAIL " + label)
func moves(directions: String) -> void:
	for direction: String in directions:
		var command: Dictionary = {"type":"move","direction":direction}
		var result: Dictionary = session.perform(command)
		check(result.accepted,"plan " + str(command) + str(result.get("reason")))
		if result.accepted: commands.append(command)
		print("PLAN ",session.state.actors," ",session.state.boxes," ",result.events)
func navigate(target: Vector3i) -> void:
	# 有界寻路只走不改箱子的公共命令；不把候选态注入正式会话。
	var queue: Array = [{"state":session.state,"path":""}]
	var visited: Dictionary = {}
	var cursor: int = 0
	while cursor < queue.size() and cursor < 600:
		var node: Dictionary = queue[cursor]; cursor += 1
		var at: Vector3i = node.state.actors.actor_1
		if at == target: moves(node.path); return
		if visited.has(at): continue
		visited[at] = true
		for direction: String in ["U","D","L","R"]:
			var result: Dictionary = Rules.apply_command(session.definition,node.state,{"type":"move","direction":direction})
			if result.accepted and result.state.boxes == session.state.boxes and not result.state.failed:
				queue.append({"state":result.state,"path":node.path+direction})
	check(false,"navigate " + str(target))
func verify() -> void:
	var witness: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter05/c05_03-witness.json"))
	var initial: Dictionary = session.state.duplicate(true)
	var hashes: Array[String] = [Rules.fingerprint(initial)]
	var events: Dictionary = {}
	var shield_checked: bool = false
	check(not initial.completed and not initial.failed and initial.automatic_consumed.is_empty(),"safe unconsumed initial")
	check(Automatic.resolve(session.definition,initial).state == initial,"initial stable")
	for index: int in range(witness.commands.size()):
		var result: Dictionary = session.perform(witness.commands[index])
		check(result.accepted and not session.state.failed,"step " + str(index+1))
		if not result.accepted: break
		for event: Dictionary in result.events:
			events[event.type] = int(events.get(event.type,0))+1
			if event.type == "entity_teleported" and event.group == "boxes":
				check(event.id == "wood" and session.state.glue_groups.is_empty(),"single unbonded wooden cargo portal")
		if index < witness.commands.size()-1: check(not session.state.completed,"no early completion")
		hashes.append(Rules.fingerprint(session.state))
		if not shield_checked and session.state.boxes.metal == Vector3i(9,5,0):
			shield_checked = true
			check(session.state.boxes.tool == Vector3i(10,5,0) and Automatic.magnetic_intents(session.definition,session.state).is_empty(),"wood shields metal ray")
			var before: String = Rules.fingerprint(session.state)
			var depth: int = session.history.size()
			navigate(Vector3i(10,4,0)); moves("DU")
			check(session.state.boxes.metal == Vector3i(10,5,0),"removing wood attracts metal")
			while session.history.size() > depth: check(session.undo(),"branch undo")
			check(Rules.fingerprint(session.state) == before,"magnet branch full restore")
	check(session.state.completed and shield_checked,"complete and magnetic branch covered")
	check(session.state.action_count == witness.actions and session.state.move_count == witness.moves and session.state.push_count == witness.pushes,"counters")
	check(events.get("box_bonded",0) == 1 and events.get("box_released",0) == 1 and events.get("box_launched",0) == 2,"bond launch split")
	check(events.get("entity_teleported",0) >= 1,"portal")
	check(session.state.automatic_consumed == ["bond","split"] and session.state.glue_groups.is_empty(),"both one-shot glues exhausted")
	check(events.get("completed",0) == 1,"completion once")
	check(session.state.boxes.tool == Vector3i(10,7,0),"tool recovered")
	print("EVENTS ",events," COUNTS ",[session.state.action_count,session.state.move_count,session.state.push_count])
	var final: String = Rules.fingerprint(session.state)
	for index: int in range(hashes.size()-2,-1,-1): check(session.undo() and Rules.fingerprint(session.state) == hashes[index],"undo " + str(index))
	check(session.state == initial and session.history.is_empty(),"initial restored")
	for command: Dictionary in witness.commands: check(session.perform(command).accepted,"repeat")
	check(Rules.fingerprint(session.state) == final,"deterministic")
	session.restart()
	check(session.state == initial and session.history.is_empty(),"restart")
	var before: String = Rules.fingerprint(session.state)
	check(not session.perform({"type":"spring","direction":"R"}).accepted and Rules.fingerprint(session.state) == before and session.history.is_empty(),"illegal command atomic")
	var random := RandomNumberGenerator.new()
	random.seed = 0xC0503
	var valid: int = 0
	for bank: int in range(4):
		session.restart()
		for index: int in range(int(bank*witness.commands.size()/4.0)): session.perform(witness.commands[index])
		for iteration: int in range(250):
			var fingerprint: String = Rules.fingerprint(session.state)
			var offset: int = random.randi_range(0,3)
			for attempt: int in range(4):
				var result: Dictionary = session.perform({"type":"move","direction":["U","D","L","R"][(offset+attempt)%4]})
				if result.accepted:
					check(session.undo() and Rules.fingerprint(session.state) == fingerprint,"C0503 bank%d iteration%d undo" % [bank,iteration])
					valid += 1
					break
				check(Rules.fingerprint(session.state) == fingerprint,"random rejection atomic")
	check(valid == 1000,"1000 valid move undo")
