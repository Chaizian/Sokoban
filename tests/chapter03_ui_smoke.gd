extends SceneTree
const App = preload("res://scenes/main.tscn")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Harness = preload("res://tests/ui_harness.gd")
var app: Control
var directory: String
var checks: int = 0
var failures: int = 0
var restored_group: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _spawn() -> void:
	app = App.instantiate()
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	await process_frame

func _run() -> void:
	Harness.isolate_window(self)
	create_timer(90).timeout.connect(func() -> void: quit(2))
	directory = ProjectSettings.globalize_path("res://../.dev-logs/c03_ui_%d" % Time.get_ticks_usec())
	await _spawn()
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	check(app._store.entries.size() == 17 and not app._store.is_unlocked(6), "third chapter exists and starts locked")
	if app._store.entries.size() != 17:
		quit(1)
		return
	var first: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	var second: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter02/witnesses.json"))
	for index: int in range(6):
		var session := Session.new()
		session.configure(app._store.entries[index].definition)
		if index < 3:
			for direction: String in str(first[session.definition.id].solution).to_upper(): session.perform({"type": "move", "direction": direction})
		else:
			for command: Dictionary in second[session.definition.id].commands: session.perform(command)
		check(session.state.completed and app._store.record_complete(index, session).ok, "valid previous chapter completion " + str(index))
	check(app._store.is_unlocked(6), "second chapter unlocks third")
	app._show_finished("c02")
	await _click("进入下一章")
	var witnesses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter03/witnesses.json"))
	for index: int in range(6, 9):
		var id: String = app._store.entries[index].id
		check(app._game != null and app._game._session.definition.id == id and app._game.level_number == index - 5 and app._game.chapter_title.contains("第三章"), "chapter-local level and title " + id)
		await _capture(id + "-initial")
		var reference := Session.new()
		reference.configure(app._game._session.definition)
		var commands: Array = witnesses[id].commands
		for step: int in range(commands.size()):
			await Harness.command(self, app._game, commands[step])
			var result: Dictionary = reference.perform(commands[step])
			check(result.accepted and Rules.fingerprint(reference.state) == Rules.fingerprint(app._game._session.state), "public-rule and actual controls match %s:%d" % [id, step])
			if not result.accepted or Rules.fingerprint(reference.state) != Rules.fingerprint(app._game._session.state):
				app.queue_free()
				await process_frame
				quit(1)
				return
			if index == 7 and not restored_group and not app._game._session.state.automatic_consumed.is_empty():
				restored_group = true
				var history_size: int = app._game._session.history.size()
				var consumed: Array = app._game._session.state.automatic_consumed.duplicate()
				var state_hash: String = Rules.fingerprint(app._game._session.state)
				app._show_menu()
				app.queue_free()
				await process_frame
				await _spawn()
				app._continue_game()
				await process_frame
				check(Rules.fingerprint(app._game._session.state) == state_hash and app._game._session.state.automatic_consumed == consumed and app._game._session.history.size() == history_size, "restart restores automatic consumed state and full undo")
		check(app._game._session.state.completed and not app._game._session.state.failed, "third chapter level completes " + id)
		await _capture(id + "-completed")
		await _click("完成本章" if index == 8 else "下一关")
	check(restored_group, "real automatic chain checkpoint was reached and restored")
	check(_text("第三章完成") and _text("已完成 3 / 3"), "third chapter ending counts own levels")
	check(not app._store.has_resume(), "chapter completion clears resume")
	app.queue_free()
	await process_frame
	await _spawn()
	check(app._store.is_completed(8) and app._store.profile.completed.size() == 9 and not app._store.has_resume(), "all nine completion records survive restart")
	app.queue_free()
	await process_frame
	print("CHAPTER03_UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _click(text: String) -> void:
	for button: Node in app.find_children("*", "Button", true, false):
		if button.text == text and button.visible and not button.disabled:
			button.pressed.emit()
			await process_frame
			return
	check(false, "missing button " + text)

func _text(text: String) -> bool:
	for label: Node in app.find_children("*", "Label", true, false):
		if label.text == text: return true
	return false

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/" + label + ("-min" if OS.get_cmdline_user_args().has("--minimum") else "") + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAPTER03 UI FAIL: " + message)
