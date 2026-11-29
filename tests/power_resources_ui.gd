extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",text)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	create_timer(110).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960,540)
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/power_ui_" + str(OS.get_process_id()))
	root.add_child(app)
	await process_frame
	app._open_height_demo("power_resources_demo")
	await process_frame
	var page: Control = app._game
	check(page != null,"demo entry")
	await Harness.command(self,page,{"type":"move","direction":"R"})
	var hash_before: String = Rules.fingerprint(page._session.state)
	page._execute_interaction({"type":"power_push"})
	check(page._modal == "action","preview")
	await Harness.press(self,KEY_ESCAPE)
	check(Rules.fingerprint(page._session.state) == hash_before,"cancel full hash")
	await Harness.press(self,KEY_E)
	check(page._modal == "choose", "self and adjacent choice")
	await Harness.press(self,KEY_E)
	check(page._modal == "action", "keyboard self preview")
	await Harness.press(self,KEY_E)
	check(page._session.state.power_boost.player,"confirmed boost")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("res://../.dev-logs/power_gpu_%s.png" % ("minimum" if OS.get_cmdline_user_args().has("--minimum") else "default")))
	await Harness.command(self,page,{"type":"move","direction":"R"})
	check(page._session.state.completed,"win UI")
	app._open_editor()
	await process_frame
	var editor: Control = app._editor
	check(editor._palette_buttons.size() == 33,"26 tools")
	editor._load_level(load("res://scripts/core/level_loader.gd").load_file("res://data/demos/power_resources_demo.json").definition)
	await process_frame
	check(editor._power_permission.button_pressed,"permission restored in advanced UI")
	editor._tool.select(24)
	editor._paint(Vector3i(1,1,0))
	check(editor.document.export_definition().pickups.size() == 2,"graphical pickup paint")
	editor._validate()
	check(editor.document.validate().ok,"painted full validation")
	editor._save_draft()
	editor._restore_draft()
	check(editor.document.export_definition().pickups.size() == 2,"draft disk roundtrip")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/power_editor_%s.png" % ("minimum" if OS.get_cmdline_user_args().has("--minimum") else "default")))
	var draft_hash: String = Rules.fingerprint(editor.document.export_definition())
	editor._play_draft()
	await process_frame
	check(editor._game != null,"draft play")
	await Harness.command(self,editor._game,{"type":"move","direction":"R"})
	await Harness.command(self,editor._game,{"type":"power_push"})
	await Harness.command(self,editor._game,{"type":"move","direction":"R"})
	check(editor._game._session.state.completed,"draft public rules complete")
	editor._return_from_play()
	await process_frame
	check(Rules.fingerprint(editor.document.export_definition()) == draft_hash,"return preserves draft")
	print("POWER GPU failures=",failures)
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
