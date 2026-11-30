extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("CLASSIC_UI FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(180).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540) if OS.get_cmdline_user_args().has("--minimum") else Vector2i(1280,720)
	var app: Control = App.instantiate()
	app.save_directory = "res://../.dev-logs/classic_ui_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	app._open_level(0)
	await process_frame
	app._show_menu()
	print("CLASSIC_UI menu=",app._page_name," warning=",app._warning)
	var main_resume: String = FileAccess.get_file_as_string(ProjectSettings.globalize_path(app.save_directory.path_join("resume.json")))
	await click(app,"经典模式")
	check(app._classic_mode and app._store.entries.size()==100,"classic entry")
	for page: int in range(5):
		app._show_classic_select(page)
		await process_frame
		await process_frame
		check(app._selection_grid.get_child_count()==20,"20 entries page "+str(page))
		for i: int in range(20):
			var button: Button = app._selection_grid.get_child(i)
			check(button.name=="ClassicLevel%03d" % (page*20+i+1) and not button.disabled,"correct selectable number")
			check(button.get_global_rect().size.x>100,"minimum card width")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/classic-page-%d-%d.png" % [page+1,root.size.x]))
	await click(app,"上一页")
	check(app._classic_page==3,"previous page button")
	await click(app,"下一页")
	check(app._classic_page==4,"next page button")
	app._open_level(99)
	await process_frame
	await process_frame
	check(app._game.final_level and app._game.level_number==100,"100th level opens and is final")
	app._show_select()
	await process_frame
	check(app._classic_page==4,"return retains selected page")
	app._show_classic_select(0)
	await process_frame
	var first: Button = app.find_child("ClassicLevel001",true,false)
	first.pressed.emit()
	await process_frame
	var witnesses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/boxworld/witnesses.json"))
	for direction: String in str(witnesses.boxworld_001).to_upper():
		await Harness.command(self,app._game,{"type":"move","direction":direction})
	check(app._game._session.state.completed and app._store.is_completed(0),"keyboard play completes and records classic first")
	await click(app,"下一关")
	check(app._game.level_number==2,"next routes to classic second")
	app._show_menu()
	await process_frame
	check(not app._classic_mode and app._store.entries.size()==17,"returns to main campaign")
	check(FileAccess.get_file_as_string(ProjectSettings.globalize_path(app.save_directory.path_join("resume.json")))==main_resume,"main resume untouched")
	await click(app,"经典模式")
	await click(app,"继续经典关卡 · 002")
	for frame: int in range(120):
		await process_frame
		if app._page_name != "restore": break
	check(app._page_name=="game" and app._game.level_number==2,"classic continue uses own resume")
	var saved := Store.new(app.save_directory.path_join("classic_boxworld"),"res://data/levels/boxworld_catalog.json")
	check(saved.load_all().ok and saved.is_completed(0) and saved.resume_presence().index==1,"independent classic progress survives fresh store")
	var original_directory: String = app._main_store._directory
	var blocker: String = original_directory.path_join("settings_blocker")
	var file := FileAccess.open(blocker,FileAccess.WRITE)
	file.store_string("fixture")
	file.close()
	app._main_store._directory = blocker
	app._save_setting("reduce_motion",true)
	check(app._main_store.has_pending(),"global setting failure retained during classic play")
	var current_screen: Control = app._screen
	app._show_select()
	check(app._screen==current_screen,"classic navigation respects global setting failure barrier")
	app._main_store._directory = original_directory
	app._show_select()
	check(not app._main_store.has_pending() and app._page_name=="classic_select","global retry succeeds before navigation")
	app._open_level(99)
	await process_frame
	for direction: String in str(witnesses.boxworld_100).to_upper():
		check(app._game._session.perform({"type":"move","direction":direction}).accepted,"last level witness accepted")
	app._game._refresh()
	app._game.session_updated.emit(app._game._session)
	check(app._game._session.state.completed and app._store.is_completed(99),"100th completion persists")
	await click(app,"完成经典挑战")
	await process_frame
	check(app.find_children("*","Button",true,false).size()==2,"final page has only directory and menu actions")
	await click(app,"返回经典选关")
	check(app._page_name=="classic_select","final return route")
	app.queue_free()
	await process_frame
	print("CLASSIC_UI checks=",checks," failures=",failures)
	quit(1 if failures else 0)
func click(app: Control,text: String) -> void:
	var found: bool = false
	for button: Node in app.find_children("*","Button",true,false):
		if button.text==text and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit();found=true;break
	check(found,"button "+text)
	await process_frame
	await process_frame
