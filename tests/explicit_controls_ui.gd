extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
var failures: int = 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",label)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	var minimum: bool = OS.get_cmdline_user_args().has("--minimum")
	if minimum: root.size=Vector2i(960,540)
	var app: Control = App.instantiate()
	app.save_directory=ProjectSettings.globalize_path("res://../.dev-logs/explicit_ui_"+str(OS.get_process_id()))
	root.add_child(app)
	await process_frame
	app._open_height_demo("explicit_controls_demo")
	await process_frame
	var page: Control = app._game
	var start: String = Rules.fingerprint(page._session.state)
	await Harness.press(self,KEY_E)
	check(page._modal=="action","E previews bomb")
	await Harness.press(self,KEY_E)
	await Harness.press(self,KEY_RIGHT)
	check(Rules.fingerprint(page._session.state)==start and page._modal=="action","E and direction cannot confirm")
	await Harness.press(self,KEY_ESCAPE)
	check(Rules.fingerprint(page._session.state)==start and page._modal.is_empty(),"cancel atomic")
	await Harness.press(self,KEY_E)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/explicit_gpu_%s.png" % ("minimum" if minimum else "default")))
	await Harness.press(self,KEY_ENTER)
	check(page._session.state.action_count==1 and page._session.state.inventory.player.wall_bomb==0,"Enter exactly one transaction")
	await Harness.press(self,KEY_Z)
	check(Rules.fingerprint(page._session.state)==start,"UI full undo")
	await Harness.command(self,page,{"type":"operate","station_id":"detonator"})
	await Harness.command(self,page,{"type":"move","direction":"R"})
	var empty: String = Rules.fingerprint(page._session.state)
	await Harness.press(self,KEY_E)
	check(Rules.fingerprint(page._session.state)==empty and page._modal.is_empty(),"empty E inert")
	await Harness.command(self,page,{"type":"move","direction":"R"})
	check(page._session.state.completed,"complete witness")
	app._open_editor()
	await process_frame
	var editor: Control = app._editor
	check(editor._palette_buttons.size()==33,"32 tools")
	editor._load_level(Loader.load_file("res://data/demos/explicit_controls_demo.json").definition)
	await process_frame
	editor._tool.select(30)
	editor._paint(Vector3i(2,1,0))
	editor._paint(Vector3i(2,2,0))
	check(editor._binding_station.is_empty() and editor.document.definition.stations.size()==2,"graphic bind")
	editor.document.undo()
	editor.document.undo()
	check(editor.document.definition.stations.size()==1,"binding undo")
	editor._save_draft()
	editor._restore_draft()
	check(editor.document.definition.stations.size()==1,"disk draft")
	var draft: String = Rules.fingerprint(editor.document.export_definition())
	editor._play_draft()
	await process_frame
	for command: Dictionary in [{"type":"operate","station_id":"detonator"},{"type":"move","direction":"R"},{"type":"move","direction":"R"}]: await Harness.command(self,editor._game,command)
	check(editor._game._session.state.completed,"editor shared play")
	editor._return_from_play()
	await process_frame
	check(Rules.fingerprint(editor.document.export_definition())==draft,"return draft")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/explicit_editor_%s.png" % ("minimum" if minimum else "default")))
	print("EXPLICIT GPU failures=",failures)
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
