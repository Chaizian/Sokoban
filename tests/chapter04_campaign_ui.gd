extends SceneTree
## C04-CAMPAIGN-UI：仅旧章使用规则 seed；目标章节始终走按钮和键盘。
const App = preload("res://scenes/main.tscn")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Harness = preload("res://tests/ui_harness.gd")
var app: Control
var directory: String
var checks: int = 0
var failures: int = 0
var resumed_element: bool = false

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
	create_timer(120).timeout.connect(func() -> void:
		printerr("CHAPTER04_CAMPAIGN_UI WATCHDOG")
		quit(2))
	directory = ProjectSettings.globalize_path("res://../.dev-logs/c04_campaign_ui_%d" % Time.get_ticks_usec())
	await _spawn()
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	check(app._store.entries.size() == 12, "formal catalog contains twelve levels")
	if app._store.entries.size() != 12:
		await _finish()
		return
	check(not app._store.is_unlocked(9) and not app._store.is_unlocked(10) and not app._store.is_unlocked(11), "fourth chapter initially locked")
	var first: Dictionary = _json("res://docs/chapter01/solver-report.json")
	var second: Dictionary = _json("res://docs/chapter02/witnesses.json")
	var third: Dictionary = _json("res://docs/chapter03/witnesses.json")
	for index: int in range(9):
		var session := Session.new()
		session.configure(app._store.entries[index].definition)
		if index < 3:
			for direction: String in str(first[session.definition.id].solution).to_upper():
				check(session.perform({"type": "move", "direction": direction}).accepted, "old chapter move")
		else:
			var report: Dictionary = second[session.definition.id] if index < 6 else third[session.definition.id]
			for command: Dictionary in report.commands:
				check(session.perform(command).accepted, "old chapter command")
		check(session.state.completed and app._store.record_complete(index, session).ok, "public-rule old completion %d" % index)
	await _click("选择关卡")
	await _level_button(8)
	for command: Dictionary in third.c03_03.commands:
		await Harness.command(self, app._game, command)
	check(app._game._session.state.completed, "third chapter final replay completes")
	await _click("完成本章")
	check(_text("第三章完成"), "third chapter ending")
	await _click("进入下一章")
	for index: int in range(9, 12):
		var id: String = "c04_%02d" % (index - 8)
		check(app._game != null and app._game._session.definition.id == id and app._game.level_number == index - 8 and app._game.chapter_title == "第四章 · 元素回廊", "formal chapter-local identity " + id)
		var report: Dictionary = _json("res://docs/chapter04/%s-witness.json" % id)
		var checkpoint_step: int = _element_checkpoint(app._game._session.definition, report.commands)
		var reference := Session.new()
		reference.configure(app._game._session.definition)
		await _capture(id + "-initial")
		for step: int in range(report.commands.size()):
			var command: Dictionary = report.commands[step]
			var before: String = Rules.fingerprint(reference.state)
			var result: Dictionary = reference.perform(command)
			await Harness.command(self, app._game, command)
			check(result.accepted and Rules.fingerprint(reference.state) == Rules.fingerprint(app._game._session.state), "%s full state step %d" % [id, step])
			if failures:
				await _finish()
				return
			var changed: bool = result.get("events", []).any(func(event: Dictionary) -> bool: return event.get("type") in ["voxel_cooled", "voxel_melted", "voxel_frozen"])
			if changed and step == checkpoint_step and not reference.state.completed and not resumed_element:
				resumed_element = true
				print("ELEMENT CHECKPOINT %s step=%d events=%s" % [id, step, str(result.events)])
				var saved_hash: String = Rules.fingerprint(reference.state)
				var history_size: int = reference.history.size()
				await _capture(id + "-element-checkpoint")
				await Harness.press(self, KEY_ESCAPE)
				await _click("返回主菜单")
				check(app._store.has_resume(), "normal menu saves checkpoint")
				app.queue_free()
				await process_frame
				await _spawn()
				await _click("继续上次作业")
				check(Rules.fingerprint(app._game._session.state) == saved_hash and app._game._session.history.size() == history_size, "recreated App restores elemental state and full history")
				await Harness.press(self, KEY_Z)
				check(Rules.fingerprint(app._game._session.state) == before, "restored undo reverses actual elemental transaction")
				await Harness.command(self, app._game, command)
				check(Rules.fingerprint(app._game._session.state) == saved_hash, "replay restored elemental transaction")
		check(reference.state.completed and app._game._session.state.completed and not app._game._session.state.failed, "formal completion " + id)
		for key: String in ["action_count", "move_count", "push_count"]:
			var expected: int = int(report[{"action_count": "actions", "move_count": "moves", "push_count": "pushes"}[key]])
			check(app._game._session.state[key] == expected, id + " " + key)
		check(app._store.is_completed(index) and app._store.profile.completed.size() == index + 1, "single completion record " + id)
		var record: Dictionary = app._store._current_record(index)
		check(record.best_moves == report.moves and record.best_pushes == report.pushes and record.best_actions == report.actions, "persisted scores " + id)
		await _capture(id + "-completed")
		if index < 11:
			check(app._store.is_unlocked(index + 1) and (index == 10 or not app._store.is_unlocked(11)), "sequential unlock " + id)
			await _click("返回选关")
			await _check_select(index)
			await _level_button(index)
			# 重玩通过真实入口再结算，确保下一关按钮的正常路由。
			for command: Dictionary in report.commands:
				await Harness.command(self, app._game, command)
			await _click("下一关")
		else:
			await _click("完成本章")
	check(resumed_element, "checkpoint contains actual elemental change")
	check(_text("第四章完成") and _text("已完成 3 / 3") and _button("进入下一章") == null, "fourth ending has own count and no out-of-range next chapter")
	check(not app._store.has_resume(), "completion clears resume")
	await _capture("ending")
	await _click("重玩与查看成绩")
	await _check_select(11)
	await _click("返回主菜单")
	app.queue_free()
	await process_frame
	await _spawn()
	check(app._store.profile.completed.size() == 12 and not app._store.has_resume(), "twelve records survive App restart")
	for index: int in range(12): check(app._store.is_completed(index), "current persisted completion %d" % index)
	await _click("选择关卡")
	await _check_select(11)
	await _click("返回主菜单")
	await _finish()

func _element_checkpoint(definition: Dictionary, commands: Array) -> int:
	var probe := Session.new()
	probe.configure(definition)
	var selected: int = -1
	for step: int in range(commands.size()):
		var result: Dictionary = probe.perform(commands[step])
		var changed: bool = result.get("events", []).any(func(event: Dictionary) -> bool: return event.get("type") in ["voxel_cooled", "voxel_melted", "voxel_frozen"])
		if changed and not probe.state.completed and (selected < 0 or absi(step - commands.size() / 2) < absi(selected - commands.size() / 2)):
			selected = step
	return selected

func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _button(text: String) -> Button:
	for node: Node in app.find_children("*", "Button", true, false):
		if node.text == text and node.is_visible_in_tree(): return node as Button
	return null

func _click(text: String) -> void:
	var button: Button = _button(text)
	check(button != null and not button.disabled, "normal button " + text)
	if button != null and not button.disabled:
		button.pressed.emit()
		await process_frame
		await process_frame

func _level_button(index: int) -> void:
	for node: Node in app.find_children("*", "Button", true, false):
		if node.text.begins_with("%02d  " % (index + 1)) and node.is_visible_in_tree() and not node.disabled:
			node.pressed.emit()
			await process_frame
			await process_frame
			return
	check(false, "select entry missing %d" % index)

func _check_select(completed_index: int) -> void:
	for index: int in range(9, 12):
		var found: bool = false
		for node: Node in app.find_children("*", "Button", true, false):
			if node.text.begins_with("%02d  " % (index + 1)) and node.is_visible_in_tree():
				found = true
				check(node.disabled == (index > completed_index + 1), "select lock %d" % index)
				if index <= completed_index: check(node.text.contains("已完成") and node.text.contains(app._store.best_label(index)), "select completion and score %d" % index)
		check(found, "select button exists %d" % index)

func _text(text: String) -> bool:
	for node: Node in app.find_children("*", "Label", true, false):
		if node.text == text and node.is_visible_in_tree(): return true
	return false

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var path: String = directory.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + label)

func _finish() -> void:
	app.queue_free()
	await process_frame
	print("CHAPTER04_CAMPAIGN_UI: %d checks, %d failures; artifacts=%s" % [checks, failures, directory])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAPTER04 CAMPAIGN UI FAIL: " + message)

