extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int=0
var failures: int=0
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("CONTINUE_SAFETY FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(50).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	var directory: String="user://continue_safety_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var app: Control=App.instantiate()
	app.save_directory=directory
	root.add_child(app)
	await process_frame
	app._start_game()
	await process_frame
	check(app._page_name=="game","fresh player starts directly")
	await Harness.command(self,app._game,{"type":"move","direction":"U"})
	var expected: String=Rules.fingerprint(app._game._session.state)
	check(app._game._session.state.action_count>0,"prepare real progress")
	app._show_menu()
	await process_frame
	var path: String=ProjectSettings.globalize_path(directory.path_join("resume.json"))
	var before: String=FileAccess.get_file_as_string(path)
	app._start_game()
	await process_frame
	var dialogs: Array[Node]=app.find_children("*","ConfirmationDialog",true,false)
	check(app._page_name=="menu" and not dialogs.is_empty(),"existing resume requires explicit replacement")
	check(FileAccess.get_file_as_string(path)==before,"prompt does not overwrite resume")
	if not dialogs.is_empty():
		var dialog: ConfirmationDialog=dialogs[0]
		check(dialog.visible and dialog.dialog_text.contains("继续"),"prompt explains how to retain progress")
		check(dialog.get_cancel_button().has_focus(),"safe retain-progress action focused by default")
		dialog.get_cancel_button().pressed.emit()
		await process_frame
		check(FileAccess.get_file_as_string(path)==before,"cancel preserves persisted state")
		app._continue_game()
		await process_frame
		check(Rules.fingerprint(app._game._session.state)==expected,"continue restores exact state after cancel")
		app._show_menu()
		app._start_game()
		await process_frame
		dialog=app.find_children("*","ConfirmationDialog",true,false)[0]
		dialog.get_ok_button().pressed.emit()
		app._show_select()
		await process_frame
		check(app._page_name=="select" and Rules.fingerprint(app._store.restore_session().session.state)==expected,"stale confirmation cannot replace a newly opened page")
		app._show_menu()
		app._start_game()
		await process_frame
		dialog=app.find_children("*","ConfirmationDialog",true,false)[0]
		dialog.get_ok_button().pressed.emit()
		await process_frame
		await process_frame
		check(app._page_name=="game" and app._game._session.state.action_count==0,"confirmed replacement starts fresh")
	app.queue_free()
	await process_frame
	print("CONTINUE_SAFETY checks=",checks," failures=",failures)
	quit(1 if failures else 0)
