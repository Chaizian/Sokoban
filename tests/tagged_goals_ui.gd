extends SceneTree
const App = preload("res://scenes/main.tscn")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Goals = preload("res://scripts/core/goal_rules.gd")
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
	directory = ProjectSettings.globalize_path("res://../.dev-logs/tagged_ui_%d" % Time.get_ticks_usec())
	app = App.instantiate()
	app.developer_tools = true
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	await _click("机制演示（展开 / 收起）")
	await _click("图形配对演示（不保存进度）")
	if app._game == null:
		check(false, "tagged demo opens")
		await _finish()
		return
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/tagged-goals-witness.json"))
	var page: Control = app._game
	check(page._controls_hint.text.contains("图形相同") and page._match_hint.text == "已配对 0 / 2", "visible matching rule and counter")
	for key: String in ["boxes:round", "boxes:square", "goals:round_goal", "goals:square_goal"]:
		check(page._board._entities[key].get_node("Tag").visible and not page._board._entities[key].get_node("Tag").text.is_empty(), "visible symbol " + key)
	var initial_hash: String = Rules.fingerprint(page._session.state)
	for command: Dictionary in report.wrong_fill_commands: await Harness.command(self, page, command)
	check(not page._session.state.completed and page._modal.is_empty() and Goals.matched_count(page._session.definition, page._session.state) == 0, "geometrically occupied but mismatched is still playable")
	for key: String in ["boxes:round", "boxes:square"]: check(not page._board._entities[key].get_node("Matched").visible, "mismatch has no green badge")
	await _capture("wrong-fill")
	for turn: int in range(4):
		page._board.rotate_camera(1)
		for key: String in ["goals:round_goal", "goals:square_goal"]:
			var badge: Label3D = page._board._entities[key].get_node("Tag") as Label3D
			check(is_equal_approx(maxf(absf(badge.position.x), absf(badge.position.z)), 0.48) and not badge.no_depth_test, "occupied goal tag remains at visible camera-facing cell edge")
			var peer: Label3D = page._board._entities[key].get_node("TagPeer") as Label3D
			check(peer.visible and peer.text == badge.text and peer.position.distance_to(badge.position) > 0.9, "two separate corners keep a symbol clear of a foreground actor")
		await _capture("wrong-fill-turn-%d" % turn)
	page._board.set_top_view(true)
	await _capture("wrong-fill-top")
	page._board.reset_camera()
	for command: Dictionary in report.wrong_fill_commands: await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(page._session.state) == initial_hash, "wrong route fully undoable")
	var reference := Session.new()
	reference.configure(page._session.definition)
	for command: Dictionary in report.commands:
		check(reference.perform(command).accepted, "public witness accepted")
		await Harness.command(self, page, command)
		check(Rules.fingerprint(page._session.state) == Rules.fingerprint(reference.state), "keyboard witness full-state match")
	check(page._session.state.completed and page._match_hint.text == "已配对 2 / 2", "matching wins with exact visible count")
	check(page._session.state.move_count == report.moves and page._session.state.push_count == report.pushes, "reference counters")
	for key: String in ["boxes:round", "boxes:square"]: check(page._board._entities[key].get_node("Matched").visible, "correct green badge")
	await _capture("completed")
	await _click("返回主菜单")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "demo cannot create campaign record or resume")
	await _click("关卡编辑器")
	var editor: Control = app._editor
	editor._import_path("res://data/demos/tagged_goals_demo.json")
	await process_frame
	check(editor.document.validate().ok and editor._tag.item_count == 4, "graphical tag selector and import")
	editor._palette_tabs.current_tab = 1
	await process_frame
	await _click("箱子")
	check(not editor._tag.disabled, "box palette enables tag selection")
	editor._tag.select(2)
	editor._grid.painted.emit(Vector3i(2, 2, 0), false)
	check(editor.document.export_definition().boxes[0].tag == "triangle" and not editor.document.validate().ok, "graphical tag brush changes box and reports imbalance")
	await _click("目标点")
	editor._grid.painted.emit(Vector3i(4, 3, 0), false)
	check(editor.document.validate().ok, "graphical target brush restores balance")
	await _click("撤销")
	await _click("撤销")
	check(editor.document.export_definition().boxes[0].tag == "circle" and editor.document.validate().ok, "editor undo restores both tags")
	editor._tag.select(3)
	var draft: String = Codec.canonical(editor.document.export_definition())
	await _click("保存草稿")
	await _click("文件 / 高级")
	await _click("加入自定义关卡")
	check(editor.repository.load_draft().ok and editor.repository.list_levels().entries.size() == 1, "tagged draft and playable file saved")
	editor._export_path(directory.path_join("tagged-export.json"))
	check(FileAccess.file_exists(directory.path_join("tagged-export.json")), "tagged JSON export")
	await _click("试玩")
	if editor._game != null:
		for command: Dictionary in report.commands: await Harness.command(self, editor._game, command)
		check(editor._game._session.state.completed and editor._game._match_hint.text == "已配对 2 / 2", "editor play uses public matching")
		await _capture("editor-play")
		await _click("返回编辑器")
		check(Codec.canonical(editor.document.export_definition()) == draft and editor._tag.selected == 3, "return retains original draft and selected tag")
	else: check(false, "editor play opened")
	editor._import_path(directory.path_join("tagged-export.json"))
	check(Codec.canonical(editor.document.export_definition()) == draft, "export import semantic roundtrip")
	await _capture("editor")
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
	print("TAGGED_GOALS_UI: %d checks, %d failures; artifacts=%s" % [checks, failures, directory])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TAGGED_GOALS UI FAIL: " + label)
