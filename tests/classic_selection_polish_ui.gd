extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("CLASSIC_POLISH FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(80).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540) if OS.get_cmdline_user_args().has("--minimum") else Vector2i(1280,720)
	var app: Control = App.instantiate()
	app.save_directory = "res://../.dev-logs/classic_polish_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	app._enter_classic()
	await process_frame
	var initial_profile: String = Codec.canonical(app._store.profile)
	for page: int in range(5):
		app._show_classic_select(page)
		await process_frame
		await process_frame
		var viewport := Rect2(Vector2.ZERO,root.get_visible_rect().size)
		check(app._selection_grid.get_child_count()==20,"20 entries")
		for node: Node in app._selection_grid.get_children():
			var button: Button = node
			check(viewport.encloses(button.get_global_rect()),"all twenty entries visible "+button.name)
			button.mouse_entered.emit()
			var n: int = int(button.name.trim_prefix("ClassicLevel"))
			check(app._classic_preview.level_id=="boxworld_%03d" % n,"hover previews correct original layout")
			check(app._classic_preview_facts.text=="%d只箱子 · %d个目标" % [app._store.entries[n-1].definition.boxes.size(),app._store.entries[n-1].definition.goals.size()],"facts reflect actual definition")
			check(app._active_session==null,"preview does not open a session")
		var first: Button = app._selection_grid.get_child(0)
		app._selection_grid.get_child(19).grab_focus()
		first.grab_focus()
		check(app._classic_preview.level_id=="boxworld_%03d" % (page*20+1),"keyboard focus previews first")
		for button: Node in app.find_children("*","Button",true,false):
			if button.is_visible_in_tree(): check(viewport.encloses(button.get_global_rect()),"navigation visible "+button.text)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/classic-polish-page-%d-%d.png" % [page+1,root.size.x]))
	check(Codec.canonical(app._store.profile)==initial_profile and not app._store.resume_presence().exists,"preview leaves progress untouched")
	app._open_level(0)
	await process_frame
	await process_frame
	check(app._game._title.text=="第001关","single readable level number")
	check(app._game._lesson.text=="按方向键，试着移动一步","classic first level has optional introductory guidance")
	check(not app._game._rule_card.visible,"opening rules do not cover board")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/classic-intro-%d.png" % root.size.x))
	var board_rect: Rect2 = app._game._board.get_global_rect()
	var before_review: String = Codec.canonical(app._game._session.state)
	app._game._tutorial_button.pressed.emit()
	await process_frame
	check(app._game._rule_card.visible and app._game._rules_intro.text.contains("只能推"),"complete rules remain accessible manually")
	app._game._tutorial_button.pressed.emit()
	await process_frame
	check(not app._game._rule_card.visible and board_rect.is_equal_approx(app._game._board.get_global_rect()),"dismissal preserves board framing")
	check(Codec.canonical(app._game._session.state)==before_review,"review does not alter puzzle")
	var witness: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/boxworld/witnesses.json"))
	for direction: String in str(witness.boxworld_001).to_upper(): await Harness.command(self,app._game,{"type":"move","direction":direction})
	check(app._game._session.state.completed,"guided classic first level still completes")
	app._show_select()
	await process_frame
	await process_frame
	app._preview_classic(0)
	check(app._classic_preview_best.text==app._store.best_label(0) and app._classic_preview_best.text.contains("10步"),"actual best visible in preview")
	for button: Node in app.find_children("*","Button",true,false):
		if button.is_visible_in_tree(): check(Rect2(Vector2.ZERO,root.get_visible_rect().size).encloses(button.get_global_rect()),"completed catalogue and continuation fit")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/classic-polish-completed-%d.png" % root.size.x))
	app._open_level(85)
	await process_frame
	app._show_menu()
	var saved_dir: String = app.save_directory
	app.queue_free()
	await process_frame
	app=App.instantiate()
	app.save_directory=saved_dir
	root.add_child(app)
	await process_frame
	app._enter_classic()
	await process_frame
	await process_frame
	check(app._classic_page==4 and app._selection_grid.get_child(0).name=="ClassicLevel081","fresh launch opens resume page")
	check(app._classic_preview.level_id=="boxworld_086","fresh page preview restores precise resume selection")
	app.queue_free()
	await process_frame
	print("CLASSIC_POLISH checks=",checks," failures=",failures)
	quit(1 if failures else 0)
