extends SceneTree
## 从源码外启动PCK/独立EXE时的QA入口；本脚本不随游戏打包。
const App = preload("res://scenes/main.tscn")
const Game = preload("res://scripts/ui/game_page.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var app: Control
var directory: String
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _spawn() -> void:
	app = App.instantiate()
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	await process_frame

func _run() -> void:
	create_timer(180).timeout.connect(func() -> void: quit(2))
	root.unfocusable = true
	node_added.connect(func(node: Node) -> void:
		if node is Game:
			node.ready.connect(func() -> void:
				var callback := Callable(node, "_on_focus_exited")
				if root.focus_exited.is_connected(callback): root.focus_exited.disconnect(callback), CONNECT_ONE_SHOT))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.has("--directory") or not args.has("--chapter-report") or not args.has("--tag-report"):
		printerr("FAIL: packed QA requires isolated directory and external command reports")
		quit(1)
		return
	directory = args[args.find("--directory") + 1]
	var chapter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--chapter-report") + 1]))
	var tags: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--tag-report") + 1]))
	await _spawn()
	if args.has("--minimum"): root.size = Vector2i(960, 540)
	check(app.find_child("MechanismDemos",true,false)==null and app.find_child("ChapterPreviews",true,false)==null,"release menu hides development entries")
	check(app.theme.default_font.resource_path=="res://assets/fonts/NotoSansCJKsc-Regular.otf","packed Chinese font dependency")
	check(app._ready_ok and app._store.entries.size() == 17, "packed catalog and seventeen definitions load")
	check(not FileAccess.file_exists("res://docs/product.md") and not FileAccess.file_exists("res://tests/ui_harness.gd") and not FileAccess.file_exists("res://tools/verify_project.ps1"), "developer files excluded from pack")
	check(app._store.save_settings({"free_select": true}).ok, "packed settings writable in isolated storage")
	app._show_settings("menu")
	await process_frame
	var volume_controls: Array[Node] = app.find_children("*","HSlider",true,false)
	check(volume_controls.size()==2,"packed master and effects volume controls")
	check(app.find_children("*","OptionButton",true,false).size()==2,"packed window mode and size controls")
	if volume_controls.size()==2: volume_controls[0].value=80
	app._show_menu()
	check(is_equal_approx(app._store.settings.master_volume,0.8),"packed leaving settings flushes volume")
	check(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")==3,"packed desktop shadow filter")
	if DisplayServer.get_name()!="headless":
		app._save_setting("window_size","1920x1080")
		await process_frame
		await process_frame
		var window_id: int=app.get_window().get_window_id()
		var usable: Rect2i=DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen(window_id))
		check(usable.encloses(Rect2i(DisplayServer.window_get_position_with_decorations(window_id),DisplayServer.window_get_size_with_decorations(window_id))),"packed enlarged window including decorations fits usable screen")
		app._save_setting("window_size","960x540")
		await process_frame
	app._open_level(0)
	await process_frame
	await process_frame
	var first_page: Control = app._game
	var first_hash: String = Rules.fingerprint(first_page._session.state)
	var first_rect: Rect2 = first_page._board.get_global_rect()
	var first_box: Dictionary=first_page._session.definition.boxes[0]
	var inspected: Dictionary=first_page._board._inspection(first_box,"boxes",first_page._session.state.boxes[first_box.id])
	check(inspected.body.contains("高度") and inspected.body.contains("图形标签") and Rules.fingerprint(first_page._session.state)==first_hash,"packed object inspection exposes runtime height and pairing read-only")
	await _press(KEY_W,true)
	check(Rules.fingerprint(first_page._session.state)==first_hash and first_page._modal.is_empty(),"packed CtrlW cannot move player")
	check(first_page._lesson.text.contains("方向键"),"packed concise first-use teaching")
	check(first_page._board._viewport.size.x >= int(first_page._board.size.x*first_page._board._render_density.x),"packed native physical board pixels")
	first_page._preview_direction("R")
	var first_report: Dictionary = first_page._predictor._cached.duplicate(true)
	check(Rules.fingerprint(first_page._session.state)==first_hash and first_page._session.history.is_empty(),"packed preview is read only")
	await _command(first_page,{"type":"move","direction":"R"})
	check(Rules.fingerprint(first_page._session.state)==Rules.fingerprint(first_report.final_state) and first_page._lesson.text.contains("Z"),"packed predicted push and tutorial feedback")
	check(first_page._board.get_global_rect().is_equal_approx(first_rect),"packed first move preserves board area")
	await _press(KEY_Z)
	first_page._toggle_help()
	await _press(_direction(first_page,"D"))
	check(Rules.fingerprint(first_page._session.state)==first_hash,"packed drawer blocks board input")
	await _press(KEY_ESCAPE)
	check(not first_page._drawer_backdrop.visible,"packed drawer Esc closes")
	if args.has("--chapter02-report"):
		var chapter02: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--chapter02-report") + 1]))
		for index: int in range(3,6):
			app._open_level(index)
			await process_frame
			var id: String = app._store.entries[index].id
			for command: Dictionary in chapter02[id].commands: await _command(app._game,command)
			check(app._game._session.state.completed and app._game._session.state.action_count == chapter02[id].actions,"packed chapter02 new controls " + id)
	app._open_level(9)
	if args.has("--chapter03-report"):
		var chapter03: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--chapter03-report") + 1]))
		for index: int in range(6,9):
			app._open_level(index)
			await process_frame
			var id: String = app._store.entries[index].id
			for command: Dictionary in chapter03[id].commands: await _command(app._game,command)
			check(app._game._session.state.completed,"packed chapter03 new controls " + id)
	if args.has("--chapter04-reports"):
		var reports_directory: String = args[args.find("--chapter04-reports") + 1]
		for index: int in range(9,12):
			app._open_level(index)
			await process_frame
			var id: String = app._store.entries[index].id
			var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(reports_directory.path_join(id + "-witness.json")))
			for command: Dictionary in report.commands: await _command(app._game,command)
			check(app._game._session.state.completed,"packed chapter04 new controls " + id)
	app._open_level(9)
	await process_frame
	for index: int in range(7): await _command(app._game, chapter.commands[index])
	var expected: String = Rules.fingerprint(app._game._session.state)
	check(not app._game._session.state.cell_overrides.main.is_empty(), "packed elemental state changed")
	app._show_menu()
	app.queue_free()
	await process_frame
	await _spawn()
	app._continue_game()
	await process_frame
	var restore_deadline: int = Time.get_ticks_msec()+15000
	while app._page_name=="restore" and Time.get_ticks_msec()<restore_deadline: await process_frame
	check(app._game!=null,"packed asynchronous restore reaches gameplay")
	if app._game==null: quit(1); return
	check(app._active_index == 9 and Rules.fingerprint(app._game._session.state) == expected and app._game._session.history.size() == 7, "packed formal resume and full undo survive App recreation")
	check(is_equal_approx(app._store.settings.master_volume,0.8),"packed volume persists across App recreation")
	app._show_menu()
	app._start_game()
	await process_frame
	var restart_prompts: Array[Node]=app.find_children("*","ConfirmationDialog",true,false)
	check(app._page_name=="menu" and restart_prompts.size()==1,"packed start protects existing resume")
	if restart_prompts.size()==1: restart_prompts[0].get_cancel_button().pressed.emit()
	await process_frame
	check(Rules.fingerprint(app._store.restore_session().session.state)==expected,"packed cancel preserves saved progress")
	app._open_editor()
	await process_frame
	var editor: Control = app._editor
	check(editor._scroll is MarginContainer,"packed editor uses fixed workspace")
	check(editor._basic_buttons.has(6) and editor._basic_buttons[6].is_visible_in_tree(),"packed goal brush directly visible")
	check(editor._grid.has_signal("zoom_requested") and editor._grid.has_signal("pan_requested"),"packed canvas navigation available")
	var overview_before: String=Codec.canonical(editor.document.export_definition())
	editor._fit_canvas()
	await process_frame
	check(Codec.canonical(editor.document.export_definition())==overview_before,"packed overview leaves draft unchanged")
	editor._reset_canvas_view()
	await process_frame
	check(editor._zoom.value==32,"packed 100 percent view returns exactly to standard scale")
	var stroke_before: String = Codec.canonical(editor.document.export_definition())
	editor.document.begin_stroke()
	editor.document.place(Vector3i(6,3,0),"wall")
	check(editor.document.cancel_stroke() and Codec.canonical(editor.document.export_definition())==stroke_before,"packed cancel stroke preserves draft")
	var incomplete_actor: Array = editor.document.definition.actors[0].position
	editor.document.place(Vector3i(incomplete_actor[0],incomplete_actor[1],incomplete_actor[2]),"air")
	editor._refresh()
	editor._view._inspect_at(Vector2(20,20))
	check(editor.document.definition.actors.is_empty() and not editor.document.validate().ok,"packed incomplete actor draft preview safe")
	editor._load_level(JSON.parse_string(stroke_before))
	editor.document.place(Vector3i(6,3,0),"wall")
	editor._refresh()
	var edited_draft: String=Codec.canonical(editor.document.export_definition())
	await _press(KEY_Z,true)
	check(Codec.canonical(editor.document.export_definition())==stroke_before,"packed editor CtrlZ")
	await _press(KEY_Y,true)
	check(Codec.canonical(editor.document.export_definition())==edited_draft,"packed editor CtrlY")
	await _press(KEY_S,true)
	check(editor.repository.load_draft().ok and not editor.document.is_dirty(),"packed editor CtrlS")


	editor._import_path("res://data/demos/tagged_goals_demo.json")
	check(editor.document.validate().ok, "packed editor imports bundled tagged JSON")
	var draft: String = Codec.canonical(editor.document.export_definition())
	editor._save_draft()
	editor._save_level()
	editor._export_path(directory.path_join("exported.json"))
	check(editor.repository.load_draft().ok and editor.repository.list_levels().entries.size() == 1 and FileAccess.file_exists(directory.path_join("exported.json")), "packed draft playable file and export writable")
	editor._play_draft()
	await process_frame
	for command: Dictionary in tags.commands: await _command(editor._game, command)
	check(editor._game._session.state.completed and editor._game._match_hint.text == "已配对 2 / 2", "packed keyboard matching game completes")
	editor._return_from_play()
	editor._import_path(directory.path_join("exported.json"))
	check(Codec.canonical(editor.document.export_definition()) == draft, "packed play return and JSON roundtrip exact")
	if args.has("--capture"):
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(directory.path_join("packed-editor.png")) == OK, "packed screenshot")
	app._show_menu()
	app._open_height_demo("glue_demo")
	await process_frame
	# 胶合演示见证前7步确实创建组合；普通自动演示的解法未经过胶合。
	var glue_initial: String = Rules.fingerprint(app._game._session.state)
	for direction: String in "DRRUUU": await _command(app._game,{"type":"move","direction":direction})
	await _command(app._game,{"type":"glue","direction":"L"})
	check(not app._game._session.state.glue_groups.is_empty(),"packed witness exercises bonded inspection")
	if not app._game._session.state.glue_groups.is_empty():
		var cargo: Dictionary = app._game._session.definition.boxes[0]
		var before_inspection: String = Rules.fingerprint(app._game._session.state)
		var details: Dictionary = app._game._board._inspection(cargo,"boxes",app._game._session.state.boxes[cargo.id])
		check(details.body.contains("粘合组合：2 箱 · 总重量 2") and Rules.fingerprint(app._game._session.state)==before_inspection,"packed real glue inspection is read-only")
	for turn: int in range(7): await _press(KEY_Z)
	check(Rules.fingerprint(app._game._session.state)==glue_initial,"packed glue inspection witness fully undoes")
	app._show_menu()
	app._open_height_demo("weighted_boxes_demo")
	await process_frame
	var weight_commands: Array[Dictionary] = [{"type": "move", "direction": "L"}, {"type": "move", "direction": "L"}, {"type": "magnet", "direction": "U"}]
	if app._game != null:
		var start: String = Rules.fingerprint(app._game._session.state)
		await _command(app._game, {"type": "move", "direction": "U"})
		check(Rules.fingerprint(app._game._session.state) == start and app._game._status.text.contains("力量不足"), "packed heavy push rejects atomically")
		for command: Dictionary in weight_commands: await _command(app._game, command)
		check(app._game._session.state.completed and app._game._session.state.action_count == 3, "packed magnet transports heavy cargo")
	else: check(false, "packed weighted JSON and scripts available")
	app._show_menu()
	app._open_editor()
	await process_frame
	editor = app._editor
	editor._import_path("res://data/demos/weighted_boxes_demo.json")
	editor._palette_buttons[22].pressed.emit()
	editor._tag.select(2)
	editor._grid.painted.emit(Vector3i(3, 2, 0), false)
	editor._palette_buttons[6].pressed.emit()
	editor._grid.painted.emit(Vector3i(2, 2, 0), false)
	check(editor.document.validate().ok and editor.document.export_definition().boxes[0].tag == "triangle" and editor.document.export_definition().boxes[0].weight == 2, "packed authoring combines heavy box with triangle tag")
	editor._play_draft()
	await process_frame
	for command: Dictionary in weight_commands: await _command(editor._game, command)
	check(editor._game._session.state.completed, "packed combined weight and label rules complete")
	if args.has("--power-report"):
		var power: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--power-report") + 1]))
		app._show_menu()
		app._open_height_demo("power_resources_demo")
		await process_frame
		for index: int in range(power.commands.size()):
			await _command(app._game, power.commands[index])
			if index == 1:
				check(app._game._session.state.power_boost[app._game._session.state.active_actor_id] and not app._game._session.state.collected_pickups.is_empty(), "packed pickup and boost state")
		check(app._game._session.state.completed and app._game._session.state.item_use_count == 1 and app._game._session.state.push_count == power.pushes, "packed powered heavy push completes")
	if args.has("--climb-report"):
		var climb_report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--climb-report") + 1]))
		app._show_menu()
		app._open_height_demo("contextual_climbing_demo")
		await process_frame
		var climb_start: String = Rules.fingerprint(app._game._session.state)
		var reached_height: bool = false
		for command: Dictionary in climb_report.commands:
			await _command(app._game, command)
			reached_height = reached_height or app._game._session.state.actors[app._game._session.state.active_actor_id].z > 0
		check(reached_height and app._game._session.state.completed and app._game._session.state.push_count == climb_report.pushes, "packed direction-only pushing and climbing complete")
		for command: Dictionary in climb_report.commands: await _press(KEY_Z)
		check(Rules.fingerprint(app._game._session.state) == climb_start, "packed contextual movement full undo")
		app._show_menu()
		app._open_editor()
		await process_frame
		editor = app._editor
		editor._import_path("res://data/demos/contextual_climbing_demo.json")
		var climb_draft: String = Codec.canonical(editor.document.export_definition())
		check(editor.document.validate().ok and not editor.document.export_definition().ladders.is_empty(), "packed editor loads ladder schema")
		var climb_export: String = directory.path_join("climbing-exported.json")
		editor._export_path(climb_export)
		editor._import_path(climb_export)
		check(Codec.canonical(editor.document.export_definition()) == climb_draft, "packed ladder JSON roundtrip exact")
	if args.has("--station-report"):
		var station_report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--station-report") + 1]))
		app._show_menu()
		app._open_height_demo("explicit_controls_demo")
		await process_frame
		var station_start: String = Rules.fingerprint(app._game._session.state)
		for command: Dictionary in station_report.commands: await _command(app._game, command)
		check(app._game._session.state.completed and app._game._session.state.action_count == station_report.actions, "packed explicit controls keyboard witness")
		for command: Dictionary in station_report.commands: await _press(KEY_Z)
		check(Rules.fingerprint(app._game._session.state) == station_start, "packed station transaction undo")
		app._show_menu()
		app._open_editor()
		await process_frame
		editor = app._editor
		editor._import_path("res://data/demos/explicit_controls_demo.json")
		var station_draft: String = Codec.canonical(editor.document.export_definition())
		check(editor.document.validate().ok and not editor.document.export_definition().stations.is_empty(), "packed editor loads stations")
		var station_export: String = directory.path_join("stations-exported.json")
		editor._export_path(station_export)
		editor._import_path(station_export)
		check(Codec.canonical(editor.document.export_definition()) == station_draft, "packed station JSON roundtrip")
	if args.has("--auto-report"):
		var auto_report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--auto-report") + 1]))
		app._show_menu()
		app._open_height_demo("automatic_mechanisms_demo")
		await process_frame
		var auto_start: String = Rules.fingerprint(app._game._session.state)
		for command: Dictionary in auto_report.commands: await _command(app._game, command)
		check(app._game._session.state.completed and app._game._session.state.action_count == auto_report.actions,"packed automatic mechanisms complete without confirmation")
		for command: Dictionary in auto_report.commands: await _press(KEY_Z)
		check(Rules.fingerprint(app._game._session.state)==auto_start,"packed automatic chain full undo")
		app._show_menu()
		app._open_editor()
		await process_frame
		editor = app._editor
		editor._import_path("res://data/demos/automatic_mechanisms_demo.json")
		var auto_draft: String = Codec.canonical(editor.document.export_definition())
		check(editor.document.validate().ok,"packed automatic editor schema")
		var auto_export: String = directory.path_join("automatic-exported.json")
		editor._export_path(auto_export)
		editor._import_path(auto_export)
		check(Codec.canonical(editor.document.export_definition())==auto_draft,"packed automatic JSON roundtrip")
	app.queue_free()
	await process_frame
	await _spawn()
	app._open_editor()
	await process_frame
	var listed: Dictionary = app._editor.repository.list_levels()
	check(listed.ok and listed.entries.size() == 1 and not app._editor.repository.best_label(listed.entries[0]).is_empty(), "packed custom level and actual score persist")
	check(app._store.has_resume(), "custom play preserves formal resume")
	app.queue_free()
	await process_frame
	await _spawn()
	for n: int in range(1,6):
		app._open_level(n+11)
		await process_frame
		var id: String = "c05_%02d" % n
		var fifth: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--chapter05-reports")+1].path_join(id+"-witness.json") if args.has("--chapter05-reports") else "res://docs/chapter05/"+id+"-witness.json"))
		check(not app._game._rule_card.visible and not app._game._lesson_details.text.is_empty(),"packed fifth rules available without forced opening "+id)
		for action: Dictionary in fifth.commands: await _command(app._game,action)
		check(app._game._session.state.completed and app._store.is_completed(n+11),"packed fifth completion "+id)
	app._show_finished("c05")
	await process_frame
	var has_next: bool = false
	for node: Node in app.find_children("*","Button",true,false):
		if node.text=="进入下一章": has_next=true
	check(not has_next,"packed final chapter has no next")
	app.queue_free()
	await process_frame
	await _spawn()
	app._open_level(0)
	await process_frame
	for i: int in range(600):
		check(app._active_session.perform({"type":"move","direction":"U" if i%2==0 else "D"}).accepted,"packed long-session move")
	app._game._refresh()
	app._save_timer.stop()
	var dispatch: Array = []
	for i: int in range(3):
		var start: int = Time.get_ticks_usec()
		app._save_in_background()
		dispatch.append((Time.get_ticks_usec()-start)/1000.0)
		while app._background_save.is_busy(): await process_frame
	check(app._store.restore_session().session.commands.size()==600,"packed background save resumes all commands")
	check(app._active_session.perform({"type":"move","direction":"U"}).accepted,"packed last movement before exit")
	var sync_started: int = Time.get_ticks_usec()
	var sync_saved: bool = app._persist_active()
	var sync_msec: float = (Time.get_ticks_usec()-sync_started)/1000.0
	check(sync_saved and app._store.restore_session().session.commands.size()==601,"packed exit barrier keeps latest movement")
	print("PACKED_SYNC_SAVE_MS ",sync_msec)
	var resume_path: String = directory.path_join("resume.json")
	var saved_text: String = FileAccess.get_file_as_string(resume_path)
	var blocked_temp: String = resume_path + ".tmp"
	check(DirAccess.make_dir_recursive_absolute(blocked_temp)==OK,"packed prepare atomic write fault")
	app._on_close_requested()
	await process_frame
	var quit_prompt: ConfirmationDialog = app._quit_dialog
	check(is_instance_valid(quit_prompt) and quit_prompt.visible,"packed failed quit offers explicit choices")
	if is_instance_valid(quit_prompt):
		check(not app._screen.can_process() and quit_prompt.get_cancel_button().has_focus(),"packed safe default and underlying input shield")
		check(FileAccess.get_file_as_string(resume_path)==saved_text,"packed failure preserves valid disk record")
		quit_prompt.canceled.emit()
		await process_frame
		check(app._quit_dialog==null and app._screen.can_process(),"packed cancel restores gameplay")
	check(DirAccess.remove_absolute(blocked_temp)==OK,"packed clear test fault")
	check(app._persist_active(),"packed save retry after fault removed")
	print("PACKED_BACKGROUND_DISPATCH_MS ",dispatch)
	app.queue_free()
	await process_frame
	print("PACKED_BUILD: %d checks, %d failures; isolated=%s" % [checks, failures, directory])
	quit(1 if failures else 0)

func _press(code: Key, control: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.ctrl_pressed = control
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	event.ctrl_pressed = control
	Input.parse_input_event(event)
	await process_frame

func _direction(page: Control, direction: String) -> Key:
	var keys: Dictionary = {"U": KEY_UP, "D": KEY_DOWN, "L": KEY_LEFT, "R": KEY_RIGHT}
	for screen: String in keys:
		if page._board.screen_direction(screen) == direction: return keys[screen]
	return KEY_NONE

func _command(page: Control, command: Dictionary) -> void:
	if command.type == "move": await _press(_direction(page, command.direction))
	elif command.type == "operate": await _press(KEY_E)
	elif command.type == "power_push":
		await _press(KEY_E)
		if page._modal == "choose": await _press(KEY_E)
	else:
		await _press(KEY_E)
		if page._modal == "choose":
			await _press(_direction(page, command.direction))
			await _press(KEY_E)
	if page._modal in ["bomb", "action"]: await _press(KEY_ENTER if page._session.definition.required_features.has("explicit_controls") else KEY_E)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
