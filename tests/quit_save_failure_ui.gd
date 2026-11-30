extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("QUIT_SAVE_FAILURE: ",label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(40).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540)
	var directory: String = "user://quit_failure_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var app: Control = App.instantiate()
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	app._start_game()
	await process_frame
	var path: String = ProjectSettings.globalize_path(directory.path_join("resume.json"))
	var original: String = FileAccess.get_file_as_string(path)
	await Harness.command(self,app._game,{"type":"move","direction":"U"})
	check(app._active_session.state.action_count == 1,"prepare unsaved action")
	app._save_timer.stop()
	var obstruction: String = path + ".tmp"
	check(DirAccess.make_dir_recursive_absolute(obstruction) == OK,"block atomic temporary write")
	var fingerprint: String = Rules.fingerprint(app._active_session.state)
	app._on_close_requested()
	await process_frame
	var dialog: ConfirmationDialog = app._quit_dialog
	check(is_instance_valid(dialog) and dialog.visible,"failed quit has explicit choices")
	if not is_instance_valid(dialog): quit(1); return
	check(dialog.get_cancel_button().has_focus(),"stay is focused by default")
	check(dialog.dialog_text.contains("已有存档") and dialog.ok_button_text == "不保存并退出","loss and preservation explained")
	check(not app._screen.can_process(),"underlying page frozen")
	await Harness.press(self,KEY_UP)
	await Harness.press(self,KEY_R)
	check(Rules.fingerprint(app._active_session.state) == fingerprint,"movement and restart do not leak")
	app._on_close_requested()
	check(app._quit_dialog == dialog,"repeated OS close reuses prompt")
	check(FileAccess.get_file_as_string(path) == original,"failure preserves prior disk record")
	dialog.canceled.emit()
	await process_frame
	check(app._quit_dialog == null and app._screen.can_process(),"cancel restores original page processing")
	check(Rules.fingerprint(app._active_session.state) == fingerprint,"cancel keeps live changes")
	check(DirAccess.remove_absolute(obstruction) == OK,"remove fault without touching save")
	check(app._persist_active(),"retry saves after fault removed")
	var saved: String = FileAccess.get_file_as_string(path)
	check(saved != original,"retry persists changed record")
	# 设置页同样不能因写入故障被强行切走，也不让旧弹窗退出新页面。
	app._show_menu()
	app._show_settings("menu")
	var settings_temp: String = ProjectSettings.globalize_path(directory.path_join("settings.json.tmp"))
	check(DirAccess.make_dir_recursive_absolute(settings_temp) == OK,"prepare settings write fault")
	app._save_setting("sfx_volume",0.4)
	app._on_close_requested()
	await process_frame
	dialog = app._quit_dialog
	check(is_instance_valid(dialog) and app._page_name == "settings","settings failure keeps settings page")
	app._show_settings("menu")
	dialog.confirmed.emit()
	check(not app._discard_on_exit and app._quit_dialog == null,"stale dialog cannot close a replacement screen")
	await process_frame
	check(app._screen.can_process(),"replacement screen remains interactive")
	check(DirAccess.remove_absolute(settings_temp) == OK and app._persist_active(),"settings retry recovers")
	# 编辑器先完成自己的草稿离开检查，随后共享进度/设置的退出失败入口。
	app._open_editor()
	await process_frame
	check(app._page_name == "editor","editor opens after retry")
	check(DirAccess.make_dir_recursive_absolute(settings_temp) == OK,"prepare editor shared-save failure")
	app._store.save_settings({"sfx_volume":0.5})
	app._on_close_requested()
	await process_frame
	check(app._quit_dialog == null and app._editor._confirm.visible,"editor draft confirmation comes first")
	app._editor._confirm.confirmed.emit()
	app._editor._confirm.hide()
	await process_frame
	dialog = app._quit_dialog
	check(is_instance_valid(dialog) and app._page_name == "editor","editor quit routes through shared failure prompt")
	if not is_instance_valid(dialog): quit(1); return
	dialog.canceled.emit()
	await process_frame
	check(app._screen.can_process() and is_instance_valid(app._editor),"cancel preserves editor")
	check(DirAccess.remove_absolute(settings_temp) == OK and app._persist_active(),"editor shared-save retry recovers")
	app._show_menu()
	# 菜单恢复过程中退出失败，任务在弹窗期间暂停，取消后接着验证。
	app._continue_game()
	check(DirAccess.make_dir_recursive_absolute(settings_temp) == OK,"prepare restore quit failure")
	app._store.save_settings({"sfx_volume":0.6})
	app._on_close_requested()
	await process_frame
	dialog = app._quit_dialog
	check(is_instance_valid(dialog) and app._page_name == "restore","restore quit has failure prompt")
	if not is_instance_valid(dialog): quit(1); return
	var processed: int = app._restore_job.processed
	await process_frame
	await process_frame
	check(app._restore_job.processed == processed,"restore validation pauses behind quit prompt")
	dialog.canceled.emit()
	var deadline: int = Time.get_ticks_msec() + 5000
	while app._page_name == "restore" and Time.get_ticks_msec() < deadline:
		await process_frame
	check(app._page_name == "game" and app._quit_dialog == null,"cancel resumes restoration")
	if app._page_name != "game":
		printerr("RESTORE_CONTEXT page=",app._page_name," warning=",app._warning)
		quit(1)
		return
	check(DirAccess.remove_absolute(settings_temp) == OK and app._persist_active(),"restore settings retry recovers")
	saved = FileAccess.get_file_as_string(path)
	check(DirAccess.make_dir_recursive_absolute(obstruction) == OK,"prepare permanent failure")
	app._on_close_requested()
	await process_frame
	dialog = app._quit_dialog
	check(is_instance_valid(dialog) and dialog.visible,"permanent failure remains escapable")
	check(FileAccess.get_file_as_string(path) == saved,"force-exit prompt preserves latest valid save")
	# 写入路径与摘要供外部进程退出后核对，不把仅发出信号视为退出已通过。
	print("QUIT_SAVE_DISK ",path," SHA256=",saved.sha256_text())
	print("QUIT_SAVE_FAILURE checks=",checks," failures=",failures)
	if failures > 0: quit(1); return
	dialog.confirmed.emit()
