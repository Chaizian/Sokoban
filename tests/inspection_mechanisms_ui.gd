extends SceneTree
const App=preload("res://scenes/main.tscn")
const Harness=preload("res://tests/ui_harness.gd")
const Rules=preload("res://scripts/core/rule_engine.gd")
const Space=preload("res://scripts/core/cell_space.gd")
var checks: int=0
var failures: int=0
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("INSPECTION_MECHANISMS FAIL: ",label)
func hover(page: Control,cell: Vector3i) -> String:
	var before: String=Rules.fingerprint(page._session.state)
	var board: Control=page._board
	var event:=InputEventMouseMotion.new()
	event.position=board.global_position+board._camera.unproject_position(board._world_position(cell)+Vector3(0,0.15,0))*board.size/Vector2(board._viewport.size)
	event.global_position=event.position
	Input.parse_input_event(event)
	await process_frame
	await process_frame
	check(page._inspection_card.visible and Rules.fingerprint(page._session.state)==before,"hover read-only")
	return page._inspection_body.text
func run() -> void:
	create_timer(65).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	var app: Control=App.instantiate()
	app.save_directory="user://inspect_mechanisms_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	app._store.save_settings({"free_select":true})
	app._open_level(5)
	await process_frame
	var page: Control=app._game
	page._tutorial_skipped=true
	page._refresh()
	var jet: Dictionary=page._session.definition.hazards[0]
	var cell: Vector3i=Space.from_array(jet.position)
	for quadrant: int in range(4):
		var text: String=await hover(page,cell)
		check(page._inspection_title.text=="喷口" and text.contains(str(int(jet.range))+" 格"),"jet range")
		var origin: Vector3=page._board._world_position(cell)
		var direction: Vector3i=Space.DIRECTIONS[jet.direction]
		var delta: Vector2=page._board._camera.unproject_position(origin+Vector3(direction.x,direction.z,direction.y))-page._board._camera.unproject_position(origin)
		var expected: String=("画面右方" if delta.x>0 else "画面左方") if absf(delta.x)>absf(delta.y) else ("画面下方" if delta.y>0 else "画面上方")
		check(text.contains(expected),"direction matches visible projection "+str(quadrant))
		page._change_camera(1)
		check(not page._inspection_card.visible,"camera hides stale inspection")
	app._open_level(4)
	await process_frame
	page=app._game
	page._tutorial_skipped=true
	page._refresh()
	var rock: Dictionary=page._session.definition.rocks[0]
	var initial: String=Rules.fingerprint(page._session.state)
	var original: Vector3i=page._session.state.rocks[rock.id]
	var text: String=await hover(page,original)
	check(page._inspection_title.text=="落石" and text.contains("高度 %d 层"%original.z),"rock initial height")
	var witnesses: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter02/witnesses.json"))
	var commands: int=0
	for command: Dictionary in witnesses.c02_02.commands:
		await Harness.command(self,page,command)
		commands+=1
		if page._session.state.rocks[rock.id]!=original: break
	var fallen: Vector3i=page._session.state.rocks[rock.id]
	check(fallen.z<original.z,"witness lowers rock")
	text=await hover(page,fallen)
	check(text.contains("高度 %d 层"%fallen.z),"rock uses runtime fallen height")
	for turn: int in range(commands): await Harness.press(self,KEY_Z)
	check(Rules.fingerprint(page._session.state)==initial,"complete rock undo")
	text=await hover(page,original)
	check(text.contains("高度 %d 层"%original.z),"undo restores inspection")
	app._open_height_demo("contextual_climbing_demo")
	await process_frame
	page=app._game
	page._tutorial_skipped=true
	page._refresh()
	for ladder: Dictionary in page._session.definition.ladders:
		text=await hover(page,Space.from_array(ladder.position))
		check(page._inspection_title.text=="梯子面" and text.contains("入口侧"),"ladder entry side clear")
	app._open_level(7)
	await process_frame
	page=app._game
	page._tutorial_skipped=true
	page._refresh()
	var glue_features: Array = page._session.definition.features.filter(func(feature: Dictionary) -> bool: return feature.kind == "glue")
	for feature: Dictionary in glue_features:
		text=await hover(page,Space.from_array(feature.position))
		check(page._inspection_title.text==("拆胶面" if feature.mode=="split" else "胶合面"),"hover identifies distinct glue face")
		check(text.contains("组合") if feature.mode=="split" else text.contains("两箱"),"trigger explains required cargo")
	var glue_witnesses: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter03/witnesses.json"))
	for command: Dictionary in glue_witnesses.c03_02.commands:
		await Harness.command(self,page,command)
		if not page._session.state.automatic_consumed.is_empty(): break
	check(not page._session.state.automatic_consumed.is_empty(),"real moves consume one-shot glue")
	var spent_labels: int = 0
	for label: Node in page._board._spring_display.find_children("*","Label3D",true,false):
		if label.text.begins_with("×"):
			spent_labels += 1
			check(label.text=="×","spent mechanism does not display configured duration as remaining uses")
	check(spent_labels>0,"consumed face has visible crossed-out state")
	for feature: Dictionary in glue_features:
		if not page._session.state.automatic_consumed.has(feature.id): continue
		text=await hover(page,Space.from_array(feature.position))
		check(text.contains("已用过") and text.contains("不能再次"),"spent face states it cannot trigger again")
	app.queue_free()
	await process_frame
	print("INSPECTION_MECHANISMS checks=",checks," failures=",failures)
	quit(1 if failures else 0)
