extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Space = preload("res://scripts/core/cell_space.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("INSPECTION FAIL: ",label)
func hover(page: Control, cell: Vector3i) -> String:
	var board: Control = page._board
	var before: String = Rules.fingerprint(page._session.state)
	var point: Vector2 = board._camera.unproject_position(board._world_position(cell)+Vector3(0,0.15,0))*board.size/Vector2(board._viewport.size)
	var event := InputEventMouseMotion.new()
	event.position = board.global_position+point
	event.global_position = event.position
	Input.parse_input_event(event)
	await process_frame
	await process_frame
	check(Rules.fingerprint(page._session.state)==before,"hover full-state read only")
	check(page._inspection_card.visible,"GUI hover card")
	check(page._inspection_body.text.contains("高度 %d 层" % cell.z),"runtime height")
	check(Rect2(Vector2.ZERO,board.size).encloses(Rect2(page._inspection_card.position,page._inspection_card.size)),"card within board")
	return page._inspection_body.text
func run() -> void:
	create_timer(100).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540) if OS.get_cmdline_user_args().has("--minimum") else Vector2i(1280,720)
	root.content_scale_size=root.size
	var app: Control=App.instantiate()
	app.save_directory="user://inspection_%d" % OS.get_process_id()
	root.add_child(app)
	await process_frame
	app._store.save_settings({"free_select":true})
	for index: int in [0,4,6,7,8,9,10,11,12,13,14,15,16]:
		if index >= app._store.entries.size(): continue
		app._open_level(index)
		await process_frame
		await process_frame
		var page: Control=app._game
		page._rules_review=false
		page._refresh()
		await process_frame
		var board: Control=page._board
		var rectangle: Rect2=board.get_global_rect()
		for box: Dictionary in page._session.definition.boxes:
			var text: String=await hover(page,page._session.state.boxes[box.id])
			check(text.contains("重量 %d" % int(box.get("weight",1))),"box weight")
			check(text.contains("金属" if box.get("material","wood")=="metal" else "木质"),"box material")
		for feature: Dictionary in page._session.definition.features:
			if feature.kind not in ["spring","glue","magnet"]: continue
			var text: String=await hover(page,Space.from_array(feature.position))
			check(text.contains("作用方向"),"mechanism direction")
		check(board.get_global_rect()==rectangle,"board stays fixed")
		if index==9:
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/inspection-%d.png" % root.size.x))==OK,"screenshot")
		await Harness.press(self,KEY_ESCAPE)
		board._inspect_at(Vector2.ZERO)
		check(not page._inspection_card.visible,"modal blocks card")
	app.queue_free()
	await process_frame
	var raw: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/c01_01.json"))
	raw.required_features.append_array(["voxel_height","water_elements","magnetic_tools","weighted_boxes","tagged_goals"])
	raw.required_features.insert(raw.required_features.find("magnetic_tools"),"ice_elements")
	raw.maps[0].voxels.append({"position":[1,2,0],"kind":"stone"})
	raw.features.append({"id":"inspection_magnet","kind":"magnet","map_id":"main","position":[1,2,0],"direction":"R","mode":"attract"})
	raw.actors[0].base_strength=2
	raw.boxes[0].merge({"tag":"circle","material":"metal","element":"water","weight":2},true)
	raw.boxes[1].tag="circle"
	raw.goals[0].position=raw.boxes[0].position.duplicate()
	raw.goals[0].accept_tag="circle"
	raw.goals[1].position=raw.boxes[1].position.duplicate()
	raw.goals[1].accept_tag="triangle"
	raw.boxes[2].tag="triangle"
	raw.goals[2].accept_tag="circle"
	raw.maps[0].voxels.append({"position":raw.boxes[2].position.duplicate(),"kind":"stone"})
	raw.boxes[2].position[2]=1
	# 合法的长信息组合：复合箱/目标位同时站在冻面上，卡片仍需留在棋盘内。
	for voxel: Dictionary in raw.maps[0].voxels:
		for box: Dictionary in [raw.boxes[0],raw.boxes[1]]:
			if voxel.position==[box.position[0],box.position[1],box.position[2]-1]: voxel.kind="glacier"
	var validation: Dictionary=load("res://scripts/core/level_loader.gd").validate(raw)
	check(validation.ok,"constructed combined fixture legal: "+str(validation.get("errors",[])))
	if validation.ok:
		var page: Control=load("res://scripts/ui/game_page.gd").new()
		page.level_definition=validation.definition
		root.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await process_frame
		page._rules_review=false
		page._refresh()
		await process_frame
		var text: String=await hover(page,page._session.state.boxes.box_1)
		check(text.contains("水元素") and text.contains("金属") and text.contains("重量 2") and text.contains("已归位") and text.contains("○ 圆"),"compound and matching shared goal")
		check(text.contains("脚下是冻面"),"compound goal retains terrain context")
		text=await hover(page,page._session.state.boxes.box_2)
		check(text.contains("标签不匹配") and text.contains("△ 三角"),"mismatching shared goal")
		check(text.contains("脚下是冻面"),"mismatching goal retains terrain context")
		text=await hover(page,page._session.state.boxes.box_3)
		check(text.contains("高度 1 层"),"elevated box")
		var before: String=Rules.fingerprint(page._session.state)
		await Harness.command(self,page,{"type":"move","direction":"R"})
		check(Rules.fingerprint(page._session.state)!=before,"actual push")
		text=await hover(page,page._session.state.boxes.box_1)
		check(not text.contains("目标要求"),"moved box no stale target")
		text=await hover(page,Space.from_array(page._session.definition.goals[0].position))
		check(text.contains("尚未归位"),"vacated goal")
		await Harness.press(self,KEY_Z)
		check(Rules.fingerprint(page._session.state)==before,"undo full state restored")
		text=await hover(page,page._session.state.boxes.box_1)
		check(text.contains("已归位"),"undo updates hover")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/inspection-combined-%d.png" % root.size.x))==OK,"combined screenshot")
		page.queue_free()
		await process_frame
		raw.actors[0].position=[6,2,1]
		raw.maps[0].voxels.append({"position":[6,2,0],"kind":"stone"})
		page=load("res://scripts/ui/game_page.gd").new()
		page.level_definition=raw
		root.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await process_frame
		check(page._loaded,"dynamic height fixture legal")
		if page._loaded:
			page._rules_review=false
			page._refresh()
			await process_frame
			var initial: String=Rules.fingerprint(page._session.state)
			await Harness.command(self,page,{"type":"move","direction":"R"})
			check(page._session.state.boxes.box_3.z==0,"box falls after actual push")
			text=await hover(page,page._session.state.boxes.box_3)
			check(text.contains("高度 0 层"),"dynamic height uses runtime")
			await Harness.press(self,KEY_Z)
			check(Rules.fingerprint(page._session.state)==initial,"fall undo full hash")
			text=await hover(page,page._session.state.boxes.box_3)
			check(text.contains("高度 1 层"),"undo restores hover height")
		page.queue_free()
		await process_frame
	var auto_page: Control=load("res://scripts/ui/game_page.gd").new()
	auto_page.level_definition=JSON.parse_string(FileAccess.get_file_as_string("res://data/demos/automatic_mechanisms_demo.json"))
	root.add_child(auto_page)
	auto_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	auto_page._rules_review=false
	auto_page._refresh()
	await process_frame
	var witness: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://docs/automatic-mechanisms-witness.json"))
	var consumed_seen: bool=false
	for command: Dictionary in witness.commands:
		await Harness.command(self,auto_page,command)
		if not auto_page._modal.is_empty(): continue
		for feature: Dictionary in auto_page._session.definition.features:
			if feature.kind!="glue": continue
			var text: String=await hover(auto_page,Space.from_array(feature.position))
			if auto_page._session.state.automatic_consumed.has(feature.id):
				consumed_seen=true
				check(text.contains("已用过") and text.contains("不能再次"),"consumed glue explains it cannot trigger again after public command")
			else: check(text.contains("一次性"),"available glue")
	check(consumed_seen,"witness reached spent glue")
	print("INSPECTION checks=",checks," failures=",failures)
	quit(1 if failures else 0)
