extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func check(ok: bool,label: String) -> void:
	if not ok: failures += 1; push_error(label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	var minimum: bool = OS.get_cmdline_user_args().has("--minimum")
	if minimum: root.size = Vector2i(960,540)
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/auto_ui_" + str(OS.get_process_id()))
	root.add_child(app)
	await process_frame
	app._open_height_demo("automatic_mechanisms_demo")
	await process_frame
	var page: Control = app._game
	var start: String = Rules.fingerprint(page._session.state)
	check(page._session.state.action_count == 0,"normalized 0 steps")
	await Harness.press(self,KEY_E)
	check(page._modal.is_empty() and page._session.state.action_count == 1,"E direct bomb no modal")
	await Harness.press(self,KEY_Z)
	check(Rules.fingerprint(page._session.state) == start,"GPU atomic undo")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/automatic_gpu_%s.png" % ("minimum" if minimum else "default")))
	app._open_editor()
	await process_frame
	var editor: Control = app._editor
	check(editor.document.definition.required_features.has("automatic_mechanisms"),"editor defaults auto")
	for index: int in [21,27,28,29,31]: check(not editor._palette_buttons[index].visible,"hide legacy tool " + str(index))
	check(editor._palette_buttons[32].visible,"split visible")
	editor._tool.select(32)
	editor._paint(Vector3i(1,3,0))
	check(editor.document.definition.features.any(func(f: Dictionary) -> bool: return f.kind == "glue" and f.mode == "split"),"graphic split")
	editor._save_draft()
	editor._restore_draft()
	check(editor.document.definition.features.any(func(f: Dictionary) -> bool: return f.kind == "glue" and f.mode == "split"),"disk auto draft")
	print("AUTO_UI failures=",failures)
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
