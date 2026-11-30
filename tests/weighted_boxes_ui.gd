extends SceneTree
const App = preload("res://scenes/main.tscn")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Harness = preload("res://tests/ui_harness.gd")
var app: Control
var directory: String
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Harness.isolate_window(self)
	create_timer(90).timeout.connect(func() -> void: quit(2))
	directory = ProjectSettings.globalize_path("res://../.dev-logs/weighted_ui_%d" % Time.get_ticks_usec())
	app = App.instantiate()
	app.developer_tools = true
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	await _click("机制演示（展开 / 收起）")
	await _click("重箱搬运演示（不保存进度）")
	if app._game == null:
		check(false, "weighted demo loads")
		await _finish()
		return
	var page: Control = app._game
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/weighted-boxes-witness.json"))
	check(page._controls_hint.text.contains("搬运力量 1") and page._board._entities["boxes:heavy"].get_node("Weight").visible, "strength and heavy badge visible")
	var start: String = Rules.fingerprint(page._session.state)
	await Harness.command(self, page, report.blocked_command)
	check(Rules.fingerprint(page._session.state) == start and page._session.history.is_empty() and page._status.text.contains("力量不足"), "weak push rejected with Chinese feedback and no history")
	await _capture("blocked-heavy")
	var reference := Session.new()
	reference.configure(page._session.definition)
	for command: Dictionary in report.commands:
		check(reference.perform(command).accepted, "public weight witness")
		await Harness.command(self, page, command)
		check(Rules.fingerprint(reference.state) == Rules.fingerprint(page._session.state), "keyboard and public state match")
	check(page._session.state.completed and page._session.state.action_count == 3 and page._session.state.move_count == 2 and page._session.state.push_count == 0, "machine transports heavy box with exact counters")
	await Harness.press(self, KEY_Z)
	check(not page._session.state.completed and page._session.state.boxes.heavy == Vector3i(3, 2, 0), "magnet action undo restores heavy cargo")
	await Harness.command(self, page, report.commands[-1])
	await _click("返回主菜单")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "weighted preview isolated from campaign")
	await _click("关卡编辑器")
	var editor: Control = app._editor
	editor._import_path("res://data/demos/weighted_boxes_demo.json")
	check(editor.document.validate().ok and editor._palette_buttons.size() == 33, "weighted import and expanded graphical palette")
	editor._palette_tabs.current_tab = 1
	await process_frame
	await _click("强力角色")
	editor._grid.painted.emit(Vector3i(3, 3, 0), false)
	check(editor.document.export_definition().actors[0].base_strength == 2 and editor._view._entities["actors:actor_1"].get_node("Strength").visible, "strong actor authoring and visible badge")
	editor._palette_tabs.current_tab = 1
	await process_frame
	await _click("箱子")
	editor._grid.painted.emit(Vector3i(3, 2, 0), false)
	check(editor.document.export_definition().boxes[0].weight == 1 and editor.document.export_definition().boxes[0].material == "metal", "light brush preserves material")
	await _click("撤销")
	check(editor.document.export_definition().boxes[0].weight == 2, "weight edit undo")
	await _click("重箱")
	editor._tag.select(2)
	editor._grid.painted.emit(Vector3i(3, 2, 0), false)
	check(editor.document.export_definition().boxes[0].tag == "triangle" and editor.document.export_definition().boxes[0].weight == 2, "heavy brush edits tag without reducing weight")
	await _click("目标点")
	editor._grid.painted.emit(Vector3i(2, 2, 0), false)
	var draft: String = Codec.canonical(editor.document.export_definition())
	var content_hash: String = Codec.content_hash(editor.document.export_definition())
	check(editor.document.validate().ok, "heavy brush produces valid draft")
	await _click("保存草稿")
	await _click("文件 / 高级")
	await _click("加入自定义关卡")
	await _click("试玩")
	if editor._game != null:
		await Harness.command(self, editor._game, report.blocked_command)
		check(editor._game._session.state.push_count == 1 and editor._game._session.state.boxes.heavy == Vector3i(3, 1, 0), "strength two manually pushes a single heavy box")
		await Harness.press(self, KEY_Z)
		for command: Dictionary in report.commands: await Harness.command(self, editor._game, command)
		check(editor._game._session.state.completed, "weighted custom play completes")
		await _capture("strong-custom-completed")
		await _click("返回编辑器")
		check(Codec.canonical(editor.document.export_definition()) == draft, "weighted play preserves authoring draft")
	else: check(false, "weighted editor play loads")
	editor._export_path(directory.path_join("weighted-export.json"))
	editor._import_path(directory.path_join("weighted-export.json"))
	check(Codec.content_hash(editor.document.export_definition()) == content_hash and editor.repository.list_levels().entries.size() == 1, "weighted JSON roundtrip and saved custom level; optional witness may be attached")
	await _capture("weighted-editor")
	await _finish()

func _click(text: String) -> void:
	for node: Node in app.find_children("*", "Button", true, false):
		if node.text.strip_edges() == text and node.is_visible_in_tree() and not node.disabled:
			node.pressed.emit()
			await process_frame
			return
	check(false, "missing button " + text)

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(directory.path_join(label + ".png")) == OK, "capture " + label)

func _finish() -> void:
	app.queue_free()
	await process_frame
	print("WEIGHTED_UI: %d checks, %d failures; artifacts=%s" % [checks, failures, directory])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
