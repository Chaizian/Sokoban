extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func check(ok: bool, label: String) -> void:
	if not ok: failures += 1; printerr("FAIL: ",label)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	var minimum: bool = OS.get_cmdline_user_args().has("--minimum")
	if minimum: root.size = Vector2i(960,540)
	var app: Control = App.instantiate()
	app.save_directory = "user://polish_" + str(OS.get_process_id())
	root.add_child(app)
	await process_frame
	app._open_height_demo("explicit_controls_demo")
	await process_frame
	var page: Control = app._game
	var before: String = Rules.fingerprint(page._session.state)
	check(not page._controls_hint.is_visible_in_tree() and page._quick_controls.is_visible_in_tree(),"compact help by default")
	check(page._quick_controls.text.contains("Enter"),"confirmation stays visible")
	page._help_toggle.pressed.emit()
	check(page._controls_hint.is_visible_in_tree(),"expand mechanisms")
	page._help_toggle.pressed.emit()
	check(Rules.fingerprint(page._session.state)==before,"help no side effects")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/polish-game-%s.png" % ("minimum" if minimum else "default")))
	app._show_menu()
	app._open_editor()
	await process_frame
	var editor: Control = app._editor
	editor._import_path("res://data/demos/explicit_controls_demo.json")
	await process_frame
	check(editor._palette_tabs.get_tab_count()==4 and editor._palette_buttons.size()==33,"four categories retain tools")
	for i: int in range(32):
		editor._palette_buttons[i].pressed.emit()
		check(editor._tool.selected==i and editor._palette_buttons[i].is_visible_in_tree(),"selected tool " + str(i))
	check(editor._palette_tabs.current_tab==3,"station category")
	editor._palette_tabs.current_tab = 0
	check(editor._tool.selected==0 and editor._palette_buttons[0].is_visible_in_tree(),"switch category selects visible first tool")
	editor._palette_tabs.current_tab = 3
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/polish-editor-%s.png" % ("minimum" if minimum else "default")))
	app.queue_free()
	await process_frame
	print("POLISH_UI failures=",failures)
	quit(1 if failures else 0)
