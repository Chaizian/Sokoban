extends SceneTree
const App = preload("res://scenes/main.tscn")
const Store = preload("res://scripts/services/campaign_store.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("BACKGROUND_UI FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(20).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	var app: Control = App.instantiate()
	app.save_directory="user://background_warning_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	app._open_level(0)
	await process_frame
	var session: RefCounted = app._active_session
	var solutions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	for direction: String in str(solutions.c01_01.solution).to_upper():
		check(session.perform({"type":"move","direction":direction}).accepted,"complete public first-level witness")
	check(session.state.completed,"real completion")
	var blocked: String = app._store._directory.path_join("profile.json.tmp")
	check(DirAccess.make_dir_absolute(blocked)==OK,"isolated profile failure")
	check(not app._persist_active() and app._store._pending.has("profile"),"failed completion retains earned score")
	check(session.undo() and not session.state.completed,"undo after failed completion")
	app._save_in_background()
	while app._background_save.is_busy(): await process_frame
	check(app._store._pending.has("profile") and not app._warning.is_empty(),"resume success keeps pending profile warning")
	check(app._game._retry_button.visible,"retry button remains visible")
	check(DirAccess.remove_absolute(blocked)==OK,"remove own empty fault directory")
	check(app._persist_active() and not app._store.has_pending() and app._warning.is_empty(),"retry saves both documents and clears warning")
	var reader := Store.new(app.save_directory)
	check(reader.load_all().ok and reader.is_completed(0) and reader.has_resume(),"score and undone position both survive reload")
	app.queue_free()
	await process_frame
	print("BACKGROUND_SAVE_UI checks=",checks," failures=",failures)
	quit(1 if failures else 0)
