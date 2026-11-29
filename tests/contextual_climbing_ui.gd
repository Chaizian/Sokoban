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
	if minimum: root.size = Vector2i(960,540)
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/contextual_ui_" + str(OS.get_process_id()))
	root.add_child(app)
	await process_frame
	app._open_height_demo("contextual_climbing_demo")
	await process_frame
	var page: Control = app._game
	check(page != null,"demo entry")
	await Harness.command(self,page,{"type":"move","direction":"R"})
	check(page._session.state.boxes.crate == Vector3i(3,3,0),"first key pushes")
	var checkpoint: String = Rules.fingerprint(page._session.state)
	var echo := InputEventKey.new()
	echo.pressed = true
	echo.echo = true
	echo.physical_keycode = Harness.screen_key(page,"R")
	Input.parse_input_event(echo)
	await process_frame
	check(Rules.fingerprint(page._session.state) == checkpoint,"held key echo cannot auto climb")
	await Harness.press(self,KEY_E)
	check(Rules.fingerprint(page._session.state) == checkpoint and page._modal.is_empty(),"E cannot climb")
	await Harness.command(self,page,{"type":"move","direction":"R"})
	check(page._session.state.actors.player == Vector3i(3,3,1),"fresh direction climbs")
	await Harness.press(self,KEY_Z)
	check(Rules.fingerprint(page._session.state) == checkpoint,"keyboard undo complete")
	await Harness.command(self,page,{"type":"move","direction":"R"})
	for direction: String in ["D","R","U"]: await Harness.command(self,page,{"type":"move","direction":direction})
	check(page._session.state.actors.player == Vector3i(4,3,1),"UI wall ladder")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/contextual_gpu_%s.png" % ("minimum" if minimum else "default")))
	for direction: String in ["R","D","L","L","U"]: await Harness.command(self,page,{"type":"move","direction":direction})
	check(page._session.state.completed,"UI completed witness")
	app._open_editor()
	await process_frame
	var editor: Control = app._editor
	check(editor._palette_buttons.size() == 33,"27 tools")
	editor._load_level(Loader.load_file("res://data/demos/contextual_climbing_demo.json").definition)
	await process_frame
	editor._tool.select(26)
	editor._direction.select(0)
	editor._paint(Vector3i(4,3,0))
	check(editor.document.definition.ladders[0].direction == "R","UI ladder direction")
	editor.document.undo()
	editor._save_draft()
	editor._restore_draft()
	check(editor.document.definition.ladders[0].direction == "U","disk draft restores ladder")
	var draft_hash: String = Rules.fingerprint(editor.document.export_definition())
	editor._play_draft()
	await process_frame
	for direction: String in ["R","R","D","R","U","R","D","L","L","U"]: await Harness.command(self,editor._game,{"type":"move","direction":direction})
	check(editor._game._session.state.completed,"editor play shared rules")
	editor._return_from_play()
	await process_frame
	check(Rules.fingerprint(editor.document.export_definition()) == draft_hash,"return preserves draft")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/contextual_editor_%s.png" % ("minimum" if minimum else "default")))
	print("CONTEXTUAL GPU failures=",failures)
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
