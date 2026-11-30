extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("TERRAIN_UI FAIL: ",label)
func assert_marks(page: Control, label: String) -> void:
	var expected: int=0
	for cell: Vector3i in page._board._cells:
		if page._board._cells[cell] in [6,7,8,9]: expected+=1
	var actual: int=0
	for node: Node in page._board._spring_display.get_children():
		if not node.has_meta("terrain_kind"): continue
		actual+=1
		check(node is MeshInstance3D,"single geometry marker "+label)
		if node.get_meta("goal_shared"):
			check(is_equal_approx(node.scale.x,0.45),"shared goal uses small corner mark "+label)
			check(absf(fposmod(node.position.x,1.0)-0.5)>0.2,"goal center kept clear "+label)
	check(actual==expected,"marker count matches actual terrain "+label)
	for node: Node in page._board._spring_display.find_children("*","Label3D",true,false):
		check(not node.text.contains("水域") and not node.text.contains("冻面") and not node.text.contains("冰障"),"no terrain word overlay "+label)
func run() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	var app: Control=App.instantiate()
	app.save_directory="user://terrain_ui_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	app._store.save_settings({"free_select":true})
	for index: int in [9,10,11]:
		app._open_level(index)
		await process_frame
		await process_frame
		var page: Control=app._game
		var id: String=app._store.entries[index].id
		var initial: String=Rules.fingerprint(page._session.state)
		assert_marks(page,id+" initial")
		if index==11:
			for goal: Dictionary in page._session.definition.goals:
				var cell:=Vector3i(goal.position[0],goal.position[1],goal.position[2])
				if page._board._cells.get(Vector3i(cell.x,cell.z-1,cell.y))!=8: continue
				var world: Vector3=page._board._world_position(cell)+Vector3(0,0.15,0)
				var local: Vector2=page._board._camera.unproject_position(world)*page._board.size/Vector2(page._board._viewport.size)
				page._board._inspect_at(local)
				check(page._inspection_card.visible and page._inspection_body.text.contains("水域"),"hover target explains hazardous footing")
				page._show_inspection({})
			await create_timer(0.15).timeout
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/terrain-ui-c04_03-960.png"))==OK,"capture shared water target")
		var witness: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter04/"+id+"-witness.json"))
		for command: Dictionary in witness.commands:
			await Harness.command(self,page,command)
			assert_marks(page,id+" moved")
		check(page._session.state.completed,id+" completes")
		for command: Dictionary in witness.commands: await Harness.press(self,KEY_Z)
		check(Rules.fingerprint(page._session.state)==initial,id+" full undo restores terrain")
		assert_marks(page,id+" undone")
	app.queue_free()
	await process_frame
	print("TERRAIN_UI checks=",checks," failures=",failures)
	quit(1 if failures else 0)
