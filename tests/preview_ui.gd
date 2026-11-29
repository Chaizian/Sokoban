extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
var max_usec: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("PREVIEW_UI FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960,540)
	var app: Control = App.instantiate()
	app.save_directory = "user://prediction_ui_"+str(OS.get_process_id())
	root.add_child(app)
	await process_frame
	app._store.settings.free_select = true
	app._open_level(0)
	await process_frame
	var page: Control = app._game
	var initial: String = Rules.fingerprint(page._session.state)
	page._toggle_observation()
	await process_frame
	check(page._drawer_backdrop.visible and root.gui_get_focus_owner()!=null,"observation has keyboard focus")
	for node: Node in page._camera_panel.find_children("*","Button",true,false):
		if node.text == "↑": node.grab_focus(); break
	await press_gui_enter()
	check(not page._drawer_backdrop.visible and page._prediction_active,"keyboard activates observation only")
	check(Rules.fingerprint(page._session.state)==initial and page._session.history.is_empty(),"observation never submits move")
	await Harness.press(self,KEY_ESCAPE)
	check(page._modal == "pause" and not page._prediction_active,"pause invalidates prediction")
	await Harness.press(self,KEY_ESCAPE)
	page.show_save_status("测试存档写入失败")
	page._preview_direction("R")
	page._clear_prediction()
	check(page._save_warning.visible and page._save_warning.text.contains("写入失败") and page._retry_button.visible,"save warning survives preview")
	page.show_save_status("")
	var has_blocked: bool = false
	for index: int in [7,10]:
		app._open_level(index)
		await process_frame
		page = app._game
		var id: String = page._session.definition.id
		var witness: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter03/witnesses.json"))[id] if index==7 else JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter04/c04_02-witness.json"))
		for direction: String in ["U","D","L","R"]:
			page._preview_direction(direction)
			if page._predictor._cached.status=="blocked": has_blocked=true
		page._clear_prediction()
		for step: int in range(witness.commands.size()):
			var command: Dictionary = witness.commands[step]
			var before: String = Rules.fingerprint(page._session.state)
			var history: int = page._session.history.size()
			var begin: int = Time.get_ticks_usec()
			page._preview_direction(command.direction)
			max_usec = maxi(max_usec,Time.get_ticks_usec()-begin)
			var report: Dictionary = page._predictor._cached.duplicate(true)
			check(report.accepted,"witness prediction ready")
			check(before==Rules.fingerprint(page._session.state) and history==page._session.history.size(),"prediction leaves full state and history unchanged")
			if step==0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/prediction_%s_%d.png"%[id,root.size.x]))
			await Harness.command(self,page,command)
			check(Rules.fingerprint(report.final_state)==Rules.fingerprint(page._session.state),"real keyboard matches predicted full chain")
			check(not page._prediction_active,"accepted move clears old overlay")
			if index == 7 and step == 0:
				for feature: Dictionary in page._session.definition.features:
					if feature.kind != "glue" or feature.mode != "bond": continue
					page._show_inspection(page._board._inspection(feature,"features",Vector3i(feature.position[0],feature.position[1],feature.position[2])))
					check(page._inspection_card.visible and page._inspection_body.text.contains("耗尽"),"spent glue inspection opened")
					await Harness.press(self,KEY_Z)
					check(not page._inspection_card.visible,"undo discards stale inspection")
					await Harness.command(self,page,command)
					check(Rules.fingerprint(report.final_state)==Rules.fingerprint(page._session.state),"replay after inspection undo exact")
					break

		check(page._session.state.completed,"formal witness completed")
	check(has_blocked,"blocked direction inspected")
	app.queue_free()
	await process_frame
	print("PREVIEW_UI checks=",checks," failures=",failures," max_usec=",max_usec)
	quit(1 if failures else 0)

func press_gui_enter() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_ENTER
	event.keycode = KEY_ENTER
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new()
	event.physical_keycode = KEY_ENTER
	event.keycode = KEY_ENTER
	Input.parse_input_event(event)
	await process_frame
