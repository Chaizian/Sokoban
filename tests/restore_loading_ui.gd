extends SceneTree
const App=preload("res://scenes/main.tscn")
const Harness=preload("res://tests/ui_harness.gd")
const Rules=preload("res://scripts/core/rule_engine.gd")
const STEPS: int=10000
var checks: int=0
var failures: int=0
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("RESTORE_UI FAIL: ",label)
func run() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	var app: Control=App.instantiate()
	app.save_directory="user://restore_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	app._open_level(0)
	await process_frame
	var session: RefCounted=app._active_session
	for step: int in range(STEPS):
		check(session.perform({"type":"move","direction":"U" if step%2==0 else "D"}).accepted,"fixture command")
	var expected: String=Rules.fingerprint(session.state)
	check(app._store.save_session(0,session).ok and app._store.save_session(0,session).ok,"prepare real backup")
	app._show_menu()
	await process_frame
	var path: String=app._store._directory.path_join("resume.json")
	var disk: String=FileAccess.get_file_as_string(path)
	check(FileAccess.file_exists(path+".bak"),"backup exists")
	var backup: String=FileAccess.get_file_as_string(path+".bak")
	app._continue_game()
	check(app._page_name=="restore" and app._game==null,"loading visible before restoration")
	await process_frame
	check(app._page_name=="restore" and app._restore_job.processed<STEPS,"bounded progress yields frame")
	var args: PackedStringArray=OS.get_cmdline_user_args()
	if args.has("--capture"):
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(args[args.find("--capture")+1])==OK,"capture actual loading page")
	for code: Key in [KEY_UP,KEY_RIGHT,KEY_E,KEY_R]: await Harness.press(self,code)
	check(app._page_name=="restore" and app._active_session==null,"movement and interaction keys do not activate partial game")
	await Harness.press(self,KEY_ESCAPE)
	check(app._page_name=="menu" and app._restore_job==null,"Esc cancels to menu")
	for frame: int in range(20): await process_frame
	check(app._page_name=="menu" and FileAccess.get_file_as_string(path)==disk,"cancel does not reopen or write disk")
	check(FileAccess.get_file_as_string(path+".bak")==backup,"cancel preserves existing backup bytes")
	app._continue_game()
	await process_frame
	app._show_select()
	for frame: int in range(20): await process_frame
	check(app._page_name=="select" and app._restore_job==null,"navigation invalidates suspended task")
	app._show_menu()
	app._continue_game()
	app._restore_job.step(STEPS,0)
	await Harness.press(self,KEY_ESCAPE)
	check(app._page_name=="menu" and FileAccess.get_file_as_string(path)==disk,"cancel wins before finished task adoption")
	app._continue_game()
	app._continue_game()
	var frames: int=0
	var deadline: int=Time.get_ticks_msec()+45000
	while app._page_name=="restore" and Time.get_ticks_msec()<deadline:
		await process_frame
		frames+=1
	print("RESTORE_UI completion page=",app._page_name," frames=",frames," job=",app._restore_job.processed if app._restore_job!=null else -1)
	check(app._page_name=="game" and frames>1,"automatic completion after multiple frames")
	if app._game!=null:
		check(Rules.fingerprint(app._active_session.state)==expected and app._active_session.history.size()==STEPS,"full state and history restored")
		for step: int in range(STEPS): app._active_session.undo()
		check(app._active_session.state.action_count==0,"restored complete undo")
	app._show_menu()
	check(app._store.save_session(0,session).ok,"prepare exit during restore")
	app._continue_game()
	var exiting_job: RefCounted=app._restore_job
	app.queue_free()
	await process_frame
	await process_frame
	check(exiting_job.done and not exiting_job.result.ok,"tree exit cancels pending restoration")
	print("RESTORE_UI checks=",checks," failures=",failures)
	quit(1 if failures else 0)
