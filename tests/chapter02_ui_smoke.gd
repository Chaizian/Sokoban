extends SceneTree
const App = preload("res://scenes/main.tscn")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var app: Control
var directory: String
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _spawn() -> void:
	app = App.instantiate()
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	await process_frame

func _run() -> void:
	load("res://tests/ui_harness.gd").isolate_window(self)
	create_timer(90).timeout.connect(func() -> void: quit(2))
	directory = ProjectSettings.globalize_path("res://../.dev-logs/c02_ui_%d" % Time.get_ticks_usec())
	await _spawn()
	if OS.get_cmdline_user_args().has("--minimum"):
		root.size = Vector2i(960, 540)
	check(app._store.entries.size() == 17, "five chapters contain seventeen levels")
	if app._store.entries.size() != 17:
		quit(1)
		return
	check(not app._store.is_unlocked(3), "second chapter initially locked")
	var first: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	for index: int in range(3):
		var session := Session.new()
		session.configure(app._store.entries[index].definition)
		for direction: String in str(first[session.definition.id].solution).to_upper():
			session.perform({"type": "move", "direction": direction})
		check(app._store.record_complete(index, session).ok, "first chapter completion prerequisite")
	check(app._store.is_unlocked(3), "first chapter completion unlocks second chapter")
	app._show_finished("c01")
	check(_text("第一章完成"), "first chapter retains independent ending")
	await _click("进入下一章")
	var witnesses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter02/witnesses.json"))
	for index: int in range(3, 6):
		var id: String = app._store.entries[index].id
		check(app._game != null and app._game._session.definition.id == id, "correct second chapter level opens")
		check(app._game.level_number == index - 2 and app._game.chapter_title.contains("第二章"), "chapter-local numbering and title")
		if index == 4:
			check(app._game._board._grid.get_cell_item(Vector3i(5, 2, 1)) == -1 and app._game._board._grid.get_cell_item(Vector3i(5, 0, 1)) == 5 and app._game._board._wall_footprints.has(Vector3i(5, 1, 0)), "simplified wall shows blocking footprint without tall occluding planes")
		await _capture(id)
		var commands: Array = witnesses[id].commands
		var start: int = 0
		if index == 3:
			for command: Dictionary in commands.slice(0, 2):
				await _command(command)
			var before: String = Rules.fingerprint(app._game._session.state)
			app._show_menu()
			app.queue_free()
			await process_frame
			await _spawn()
			app._continue_game()
			await process_frame
			check(Rules.fingerprint(app._game._session.state) == before and app._game._session.history.size() == 2, "second chapter resume restores exact state and undo history")
			start = 2
		for command: Dictionary in commands.slice(start):
			await _command(command)
		check(app._game._session.state.completed and not app._game._session.state.failed, "chapter two witness completes")
		check(app._game._session.state.action_count == int(witnesses[id].actions), "runtime counters match witness")
		await _click("完成本章" if index == 5 else "下一关")
	check(_text("第二章完成") and _text("已完成 3 / 3"), "second chapter ending counts only its own three levels")
	check(not app._store.has_resume(), "final completion clears resume")
	await _capture("finished")
	app.queue_free()
	await process_frame
	await _spawn()
	check(app._store.is_completed(5) and not app._store.has_resume(), "second chapter completion survives restart")
	print("CHAPTER02_UI: %d checks, %d failures" % [checks, failures])
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _command(command: Dictionary) -> void:
	var before: int = app._game._session.state.action_count
	await load("res://tests/ui_harness.gd").command(self, app._game, command)
	check(app._game._session.state.action_count == before + 1, "simplified controls execute one witnessed action")

func _key(code: Key, pressed: bool, shift: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.shift_pressed = shift
	Input.parse_input_event(event)

func _click(label: String) -> void:
	for button: Node in app.find_children("*", "Button", true, false):
		if button.text == label and button.visible and not button.disabled:
			button.pressed.emit()
			await process_frame
			return
	check(false, "button missing: " + label)

func _text(label: String) -> bool:
	for node: Node in app.find_children("*", "Label", true, false):
		if node.text == label:
			return true
	return false

func _capture(label: String) -> void:
	if OS.get_cmdline_user_args().has("--capture"):
		for frame: int in range(3):
			await process_frame
		await RenderingServer.frame_post_draw
		var suffix: String = "-min" if OS.get_cmdline_user_args().has("--minimum") else ""
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/c02-" + label + suffix + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAPTER02 UI FAIL: " + message)
