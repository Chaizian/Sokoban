extends SceneTree
const App=preload("res://scenes/main.tscn")
const Store=preload("res://scripts/services/campaign_store.gd")
const Session=preload("res://scripts/game/game_session.gd")
const Rules=preload("res://scripts/core/rule_engine.gd")
const Harness=preload("res://tests/ui_harness.gd")
var checks: int=0
var failures: int=0
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("DEFERRED_UI FAIL: ",label)
func run() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	var directory: String="user://deferred_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var store:=Store.new(directory)
	check(store.load_all().ok,"prepare store")
	var session:=Session.new()
	session.configure(store.entries[0].definition)
	var total: int=10000 if OS.get_cmdline_user_args().has("--long") else 1000
	for move: int in range(total):
		if not session.perform({"type":"move","direction":"U" if move%2==0 else "D"}).accepted: quit(1); return
	check(store.save_session(0,session).ok and store.save_session(0,session).ok,"prepare long resume and independent backup")
	var expected: String=Rules.fingerprint(session.state)
	var path: String=store._directory.path_join("resume.json")
	var disk: String=FileAccess.get_file_as_string(path)
	var app: Control=App.instantiate()
	app.save_directory=directory
	var start: int=Time.get_ticks_usec()
	root.add_child(app)
	var ready_ms: float=(Time.get_ticks_usec()-start)/1000.0
	await process_frame
	check(app._page_name=="menu" and app._game==null,"startup menu without partial game")
	check(app._store.resume_presence().status=="unverified","startup does not pretend proof exists")
	var resume_button: Button
	for node: Node in app.find_children("*","Button",true,false):
		if node.text=="继续上次作业": resume_button=node
	check(resume_button!=null and not resume_button.disabled,"unverified existing record can continue")
	app._start_game()
	await process_frame
	var prompts: Array[Node]=app.find_children("*","ConfirmationDialog",true,false)
	check(not prompts.is_empty() and app._page_name=="menu" and FileAccess.get_file_as_string(path)==disk,"unverified record protected before overwrite")
	if not prompts.is_empty():
		prompts[0].canceled.emit()
		await process_frame
	var continue_start: int=Time.get_ticks_usec()
	app._continue_game()
	check(app._page_name=="restore","continue starts real validation")
	var deadline: int=Time.get_ticks_msec()+45000
	var max_frame_ms: float=0.0
	while app._page_name=="restore" and Time.get_ticks_msec()<deadline:
		var frame_start: int=Time.get_ticks_usec()
		await process_frame
		max_frame_ms=maxf(max_frame_ms,(Time.get_ticks_usec()-frame_start)/1000.0)
	var continue_ms: float=(Time.get_ticks_usec()-continue_start)/1000.0
	check(app._game!=null and Rules.fingerprint(app._active_session.state)==expected and app._active_session.history.size()==total,"verified full state adopted")
	check(app._store._save_replay==null,"adoption does not synchronously revalidate proven history")
	app.queue_free()
	await process_frame
	var invalid_data: Dictionary=store._resume.duplicate(true)
	invalid_data.commands[1]={"type":"wall_bomb","direction":"U"}
	check(store._valid_document("resume",invalid_data),"bad witness fixture passes structure validation")
	var file:=FileAccess.open(path,FileAccess.WRITE)
	check(file!=null,"prepare structurally valid bad witness")
	if file!=null:
		file.store_string(JSON.stringify(invalid_data))
		file.close()
	var invalid_bytes: String=FileAccess.get_file_as_string(path)
	app=App.instantiate()
	app.save_directory=directory
	root.add_child(app)
	await process_frame
	check(app._page_name=="menu" and app._store.resume_presence().status=="unverified","bad witness is explicitly unverified at startup")
	check(app._store._resume.commands[1]==invalid_data.commands[1],"bad witness loaded from primary rather than backup")
	app._continue_game()
	deadline=Time.get_ticks_msec()+15000
	while app._page_name=="restore" and Time.get_ticks_msec()<deadline: await process_frame
	check(app._page_name=="menu" and app._game==null and not app._warning.is_empty(),"failed full validation cannot create game")
	check(FileAccess.get_file_as_string(path)==invalid_bytes,"failed deferred validation preserves original file")
	app.queue_free()
	await process_frame
	file=FileAccess.open(path,FileAccess.WRITE)
	if file!=null: file.store_string("{"); file.close()
	app=App.instantiate()
	app.save_directory=directory
	root.add_child(app)
	await process_frame
	var recovery_visible: bool=false
	for label: Node in app.find_children("*","Label",true,false):
		if label.is_visible_in_tree() and label.text.contains("已读取备份"): recovery_visible=true
	check(recovery_visible,"startup backup recovery notice remains visible")
	for button: Node in app.find_children("*","Button",true,false):
		if button.is_visible_in_tree(): check(root.get_visible_rect().encloses(button.get_global_rect()),"warning menu button fits "+button.text)
	app.queue_free()
	await process_frame
	var future_dir: String=ProjectSettings.globalize_path(directory.path_join("future"))
	DirAccess.make_dir_recursive_absolute(future_dir)
	var future_path: String=future_dir.path_join("resume.json")
	var future_data: Dictionary=store._resume.duplicate(true)
	future_data.schema_version=999
	file=FileAccess.open(future_path,FileAccess.WRITE)
	if file!=null: file.store_string(JSON.stringify(future_data)); file.close()
	var future_bytes: String=FileAccess.get_file_as_string(future_path)
	app=App.instantiate()
	app.save_directory=future_dir
	root.add_child(app)
	await process_frame
	check(app._store.resume_presence().exists and app._store.resume_presence().status=="invalid","future record remains present and invalid")
	for button: Node in app.find_children("*","Button",true,false):
		if button.is_visible_in_tree(): check(root.get_visible_rect().encloses(button.get_global_rect()),"future warning menu button fits "+button.text)
	app._start_game()
	await process_frame
	prompts=app.find_children("*","ConfirmationDialog",true,false)
	check(not prompts.is_empty() and FileAccess.get_file_as_string(future_path)==future_bytes,"future record cannot be silently replaced")
	app.queue_free()
	await process_frame
	app=App.instantiate()
	app.save_directory=directory.path_join("fresh")
	root.add_child(app)
	await process_frame
	app._start_game()
	check(app._game!=null and app._active_session.state.action_count==0,"fresh challenge still starts normally")
	check(FileAccess.file_exists(app._store._directory.path_join("resume.json")) and app._store._resume.commands.is_empty(),"fresh challenge saves initial slot before first move")
	app.queue_free()
	await process_frame
	print("DEFERRED_UI checks=",checks," failures=",failures," ready_sync_ms=",ready_ms," continue_ms=",continue_ms," max_restore_frame_ms=",max_frame_ms)
	quit(1 if failures else 0)
