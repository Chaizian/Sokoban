extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Automatic = preload("res://scripts/core/automatic_rules.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("C03 AUTO FAIL: " + message)
func plain(value: Variant) -> Variant:
	if value is Vector3i: return [value.x,value.y,value.z]
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in value: result[str(key)] = plain(value[key])
		return result
	if value is Array:
		var result: Array = []
		for item: Variant in value: result.append(plain(item))
		return result
	return value
func run() -> void:
	var path: String = "res://docs/chapter03/witnesses.json"
	var reports: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var selected: String = ""
	var record: bool = OS.get_cmdline_user_args().has("--record")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--level="): selected = arg.trim_prefix("--level=")
	for id: String in reports:
		if not selected.is_empty() and id != selected: continue
		var loaded: Dictionary = Loader.load_file("res://data/levels/" + id + ".json")
		check(loaded.ok,id + " Loader " + str(loaded.errors))
		if not loaded.ok: continue
		var definition: Dictionary = loaded.definition
		check(definition.revision == 3,id + " revision3")
		check(definition.required_features.slice(-2) == ["contextual_climbing","automatic_mechanisms"],id + " ordered capabilities")
		check(not definition.required_features.has("explicit_controls") and definition.stations.is_empty() and definition.ladders.is_empty(),id + " no explicit stations")
		var session := Session.new()
		session.configure(definition)
		var initial: Dictionary = session.state.duplicate(true)
		await capture(definition,session.state,id + "-initial")
		check(not initial.has("initial_error") and not initial.failed,id + " safe initial")
		check(initial.get("automatic_consumed",[]).is_empty() and initial.get("glue_groups",{}).is_empty(),id + " no initial glue consumption")
		check(initial.action_count == 0 and initial.move_count == 0 and initial.push_count == 0,id + " zero initial counters")
		var settled: Dictionary = Automatic.resolve(definition,initial)
		check(settled.ok and settled.state == initial,id + " initial stable")
		for box: Dictionary in definition.boxes: check(initial.boxes[box.id] == Vector3i(box.position[0],box.position[1],box.position[2]),id + " initial boxes unchanged")
		var hashes: Array[String] = [Rules.fingerprint(initial)]
		var checkpoints: Array[Dictionary] = []
		var event_types: Array[String] = []
		var chained: bool = false
		for index: int in range(reports[id].commands.size()):
			var command: Dictionary = reports[id].commands[index]
			check(command.type == "move",id + " public move only")
			boundaries(session,id)
			var result: Dictionary = session.perform(command)
			check(result.accepted and not session.state.failed,"%s step%d %s reason=%s actor=%s boxes=%s" % [id,index+1,command,result.get("reason",""),session.state.actors,session.state.boxes])
			if not result.accepted or session.state.failed: break
			var types: Array[String] = []
			for event: Dictionary in result.events:
				types.append(event.type)
				if not event_types.has(event.type): event_types.append(event.type)
			if types.has("box_bonded") and types.has("box_launched"): chained = true
			if types.has("box_bonded"):
				check(types.find("box_bonded") < types.find("box_launched"),id + " bond precedes group launch")
				check(types.count("box_launched") == 2,id + " two members transported")
				check(types.find("box_released") > types.find("box_launched"),id + " split after transport")
			if types.has("box_launched"): await capture(definition,session.state,id + "-transported")
			hashes.append(Rules.fingerprint(session.state))
			checkpoints.append({"step":index+1,"command":command,"state":plain(session.state),"fingerprint":hashes.back(),"events":plain(result.events)})
		check(session.state.completed,id + " completed")
		check(event_types.has("box_launched"),id + " spring used")
		if definition.required_features.has("glue_boxes"):
			check(chained,id + " same-command bond spring")
			check(event_types.has("box_released") and session.state.glue_groups.is_empty(),id + " split delivered")
			check(session.state.automatic_consumed.size() == 2,id + " both glue consumed")
		if definition.required_features.has("ice_floors"): check(event_types.has("entity_slid"),id + " ice used")
		if definition.required_features.has("portal_tiles"): check(event_types.has("entity_teleported"),id + " portal used")
		print(id," COUNTS ",[session.state.action_count,session.state.move_count,session.state.push_count]," completed=",session.state.completed," events=",event_types)
		await capture(definition,session.state,id + "-completed")
		if not record: check(session.state.action_count == reports[id].actions and session.state.move_count == reports[id].moves and session.state.push_count == reports[id].pushes,id + " counters")
		var actual: Dictionary = {"revision":3,"status":"verified_public_move","commands":reports[id].commands,"actions":session.state.action_count,"moves":session.state.move_count,"pushes":session.state.push_count,"optimal":false,"initial_stable":settled.ok and settled.state == initial,"content_hash":session.state.level_hash,"initial_fingerprint":hashes[0],"final_fingerprint":hashes.back(),"checkpoints":checkpoints}
		for index: int in range(hashes.size()-2,-1,-1): check(session.undo() and Rules.fingerprint(session.state) == hashes[index],id + " exact undo")
		check(session.state == initial and session.commands.is_empty(),id + " undo to initial")
		for command: Dictionary in reports[id].commands:
			if not session.perform(command).accepted: check(false,id + " replay rejected"); break
		check(session.state.completed and Rules.fingerprint(session.state) == hashes.back(),id + " repeat")
		session.restart()
		check(session.state == initial and session.history.is_empty(),id + " restart")
		if not OS.get_cmdline_user_args().has("--skip-fuzz"): fuzz(definition,reports[id].commands)
		if id == "c03_03": danger(definition)
		if record and failures == 0: reports[id] = actual
	if record and failures == 0:
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(reports,"  ")+"\n")
		file.close()
	print("CHAPTER03 AUTOMATIC: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
func boundaries(session: RefCounted, id: String) -> void:
	var before: String = Rules.fingerprint(session.state)
	var count: int = session.commands.size()
	for kind: String in ["climb","spring","glue","magnet","wall_bomb","power_push"]:
		check(not session.perform({"type":kind,"direction":"R"}).accepted,id + " reject legacy " + kind)
	check(not session.perform({"type":"operate","station_id":"missing"}).accepted,id + " reject old station")
	check(Rules.fingerprint(session.state) == before and session.commands.size() == count,id + " rejection atomic")
func danger(definition: Dictionary) -> void:
	var session := Session.new()
	session.configure(definition)
	for direction: String in ["R","D","R"]: check(session.perform({"type":"move","direction":direction}).accepted,"danger reachable approach")
	var before: String = Rules.fingerprint(session.state)
	var count: int = session.commands.size()
	var result: Dictionary = session.perform({"type":"move","direction":"D"})
	check(not result.accepted and not session.state.failed,"void direction rejects instead of accepted+failed")
	check(Rules.fingerprint(session.state) == before and session.commands.size() == count,"void rejection complete hash/history unchanged")
func fuzz(definition: Dictionary, commands: Array) -> void:
	# 银行由真实move前缀重放建立，不注入state；覆盖初态/运输后/交付过程。
	var random := RandomNumberGenerator.new()
	random.seed = 0xC03B
	var valid: int = 0
	for bank: int in range(4):
		var session := Session.new()
		session.configure(definition)
		var prefix: int = mini(commands.size()-1,int(bank*commands.size()/4.0))
		for index: int in range(prefix): check(session.perform(commands[index]).accepted,"fuzz reachable bank")
		for iteration: int in range(250):
			var before: String = Rules.fingerprint(session.state)
			var directions: Array[String] = ["U","D","L","R"]
			var offset: int = random.randi_range(0,3)
			var accepted: bool = false
			for attempt: int in range(4):
				var result: Dictionary = session.perform({"type":"move","direction":directions[(offset+attempt)%4]})
				if result.accepted:
					check(session.undo() and Rules.fingerprint(session.state) == before,"C03B undo %s bank%d iteration%d" % [definition.id,bank,iteration])
					valid += 1
					accepted = true
					break
				check(not session.state.failed and Rules.fingerprint(session.state) == before,"C03B rejected move atomic")
			if not accepted: break
	check(valid == 1000,definition.id + " 1000 valid move/undo")
func capture(definition: Dictionary, state: Dictionary, label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	var board = load("res://scripts/ui/board_view_3d.gd").new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.display(definition,state)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var path: String = ProjectSettings.globalize_path("res://.dev-logs/c03-auto-" + label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK,"capture " + label)
	board.queue_free()
	await process_frame
