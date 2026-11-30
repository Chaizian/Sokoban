extends SceneTree
const APP: PackedScene = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
var app: Control
var failed: int = 0
var checks: int = 0
var directory: String
var capture: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _spawn() -> void:
	app = APP.instantiate() as Control
	app.catalog_path = "res://tests/fixtures/catalog_chapter01.json"
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	await process_frame
	if "--minimum" in OS.get_cmdline_user_args():
		root.size = Vector2i(960, 540)
	await process_frame

func _run() -> void:
	# 输入由脚本注入，窗口不争抢桌面焦点；失焦暂停另作显式验证。
	load("res://tests/ui_harness.gd").isolate_window(self)
	create_timer(90.0).timeout.connect(func() -> void:
		printerr("APP FAIL: timed out")
		quit(2))
	capture = "--capture" in OS.get_cmdline_user_args()
	directory = ProjectSettings.globalize_path("res://../.dev-logs/v1-app-" + str(Time.get_ticks_usec()))
	await _spawn()
	await _capture("menu")
	check(_find_button("开始挑战") != null and _find_button("选择关卡") != null, "menu entry")
	check(_find_button("继续上次作业").disabled, "new profile cannot continue")
	await _click("选择关卡")
	var second: Button = _find_button_contains("02  ")
	check(second != null and second.disabled, "second initially locked")
	await _click("返回主菜单")
	await _click("开始挑战")
	check(_text("01  /  站到另一边"), "chapter demo first entry")
	var viewport: SubViewport = app._game._board._viewport
	var visible_surface: bool = false
	for child: Node in app._game._board.get_children():
		if child is TextureRect and child.texture == viewport.get_texture():
			visible_surface = child.is_visible_in_tree() and child.size.x > 0 and child.size.y > 0
	check(viewport is SubViewport and visible_surface, "game uses real 3D viewport")
	check(not app._game._help_details.visible, "help starts concise")
	var before_help: String = Rules.fingerprint(app._game._session.state)
	await _click("操作与图例 ＋")
	check(app._game._help_details.visible, "help expands")
	await _click("收起操作与图例 －")
	check(not app._game._help_details.visible and Rules.fingerprint(app._game._session.state) == before_help, "help closes without board changes")
	app._game._on_focus_exited()
	check(app._game._modal == "pause", "focus loss pauses actual game page")
	await _key(KEY_ESCAPE)
	await _capture("01")
	await _world("U")
	check(_text("移动 1 / 推动 0"), "keyboard walk")
	await _key(KEY_H)
	check(_text("关卡提示 · 1/3"), "hint")
	await _click("再看一条")
	check(_text("关卡提示 · 2/3"), "hint stage advances")
	await _capture("hint")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	var quadrant: int = app._game._board.camera_quadrant
	await _capture("pause")
	await _key(KEY_BRACKETRIGHT)
	check(app._game._board.camera_quadrant == quadrant, "pause blocks camera")
	await _click("返回主菜单")
	check(not _find_button("继续上次作业").disabled, "resume advertised")
	app.queue_free()
	await process_frame
	await _spawn()
	await _click("继续上次作业")
	check(_text("移动 1 / 推动 0"), "disk restore counters")
	await _key(KEY_Z)
	check(_text("移动 0 / 推动 0"), "restored undo")
	var before: String = Rules.fingerprint(app._game._session.state)
	await _key(KEY_BRACKETRIGHT)
	check(app._game._board.camera_quadrant == 1, "camera rotates through actual key")
	await _key(KEY_V)
	check(app._game._board.top_view, "top view")
	check(Rules.fingerprint(app._game._session.state) == before, "camera never changes rules")
	await _key(KEY_C)
	check(app._game._board.camera_quadrant == 0 and not app._game._board.top_view, "camera reset")
	check(app._game._board.camera_preset == "gameplay", "default approved camera style")
	await _key(KEY_B)
	check(not app._game._board.cutaway_walls, "full voxel wall mode")
	await _capture("full-walls")
	check(Rules.fingerprint(app._game._session.state) == before, "wall cutaway never changes rules")
	await _key(KEY_B)
	check(app._game._board.cutaway_walls, "wall cutaway restored")
	var reports: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	for index: int in range(3):
		var id: String = "c01_%02d" % (index + 1)
		await _capture("%02d" % (index + 1))
		# 第二关旋转后按映射操作，验证UI没有把屏幕键直接当世界方向。
		if index == 1:
			await _key(KEY_BRACKETRIGHT)
		for direction: String in str(reports[id].solution).to_upper():
			await _world(direction)
		check(_text("货物归位，作业完成"), id + " completion")
		if not app._game._session.state.completed:
			printerr("APP DIAGNOSTIC: %s modal=%s moves=%d focus=%s" % [id, app._game._modal, app._game._session.state.move_count, root.has_focus()])
		if index == 0:
			await _capture("completed")
		check(app._game._session.state.move_count == int(reports[id].moves), id + " counters")
		if index == 0:
			await _key(KEY_Z)
			check(not app._game._session.state.completed, "undo completion")
			await _world(str(reports[id].solution).right(1).to_upper())
			check(app._game._session.state.completed, "redo completion")
		if index < 2:
			await _click("下一关")
		else:
			await _click("完成本章")
	check(_text("第一章完成") and _text("已完成 3 / 3"), "chapter complete screen")
	await _capture("finished")
	await _click("重玩与查看成绩")
	for prefix: String in ["01  ", "02  ", "03  "]:
		var button: Button = _find_button_contains(prefix)
		check(button != null and not button.disabled, "chapter unlocked " + prefix)
	await _click("返回主菜单")
	check(_find_button("继续上次作业").disabled, "last completion clears resume")
	app.queue_free()
	await process_frame
	await _spawn()
	check(app._store.is_completed(0) and app._store.is_completed(1) and app._store.is_completed(2), "completion persists without menu progress text")
	await _click("设置")
	for node: Node in app.find_children("*", "CheckButton", true, false):
		var toggle := node as CheckButton
		if toggle.text == "自由选择关卡":
			toggle.button_pressed = true
	await process_frame
	await _click("返回主菜单")
	app.queue_free()
	await process_frame
	await _spawn()
	await _click("设置")
	for node: Node in app.find_children("*", "CheckButton", true, false):
		var toggle := node as CheckButton
		if toggle.text == "自由选择关卡":
			check(toggle.button_pressed, "setting persists")
	await _click("返回主菜单")
	print("APP_SMOKE: %d checks, %d failed; isolated directory %s" % [checks, failed, directory])
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)

func _capture(label: String) -> void:
	if not capture:
		return
	for frame: int in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var suffix: String = "-min" if "--minimum" in OS.get_cmdline_user_args() else ""
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/v15-app-" + label + suffix + ".png"))

func _world(direction: String) -> void:
	var keys: Dictionary = {"U": KEY_UP, "D": KEY_DOWN, "L": KEY_LEFT, "R": KEY_RIGHT}
	for screen_direction: String in keys:
		if app._game._board.screen_direction(screen_direction) == direction:
			await _key(keys[screen_direction])
			return
	check(false, "world direction maps to a key")

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame

func _find_button(text: String) -> Button:
	for node: Node in app.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == text and button.is_visible_in_tree():
			return button
	return null

func _find_button_contains(text: String) -> Button:
	for node: Node in app.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text.contains(text) and button.is_visible_in_tree():
			return button
	return null

func _click(text: String) -> void:
	var button: Button = _find_button(text)
	check(button != null and not button.disabled, "button available: " + text)
	if button != null and not button.disabled:
		button.pressed.emit()
	await process_frame
	await process_frame

func _text(text: String) -> bool:
	for node: Node in app.find_children("*", "Label", true, false):
		var label := node as Label
		if label.text == text and label.is_visible_in_tree():
			return true
	return false

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		printerr("APP FAIL: " + label)
