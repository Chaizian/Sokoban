extends SceneTree
const Page = preload("res://scripts/ui/game_page.gd")
const Fixture = preload("res://tests/test_glue_rules.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("INSPECT_GLUE FAIL: ", label)
func hover(page: Control, id: String) -> String:
	page._refresh()
	await process_frame
	await process_frame
	var before: String = Rules.fingerprint(page._session.state)
	var definition_before: Dictionary = page._session.definition.duplicate(true)
	var board: Control = page._board
	var event := InputEventMouseMotion.new()
	event.position = board.global_position + board._camera.unproject_position(board._world_position(page._session.state.boxes[id]) + Vector3(0,0.15,0)) * board.size / Vector2(board._viewport.size)
	event.global_position = event.position
	Input.parse_input_event(event)
	await process_frame
	await process_frame
	check(page._inspection_card.visible and page._inspection_title.text == "货箱", "real hover " + id)
	check(before == Rules.fingerprint(page._session.state) and definition_before == page._session.definition, "read only")
	check(Rect2(Vector2.ZERO, board.size).encloses(Rect2(page._inspection_card.position, page._inspection_card.size)), "card within board")
	check(page._inspection_card.get_global_rect().encloses(page._inspection_body.get_global_rect()), "body within card")
	return page._inspection_body.text
func run() -> void:
	create_timer(60).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540)
	root.content_scale_size = root.size
	for mode: String in ["timed", "permanent", "anchor"]:
		var data: Dictionary = Fixture.fixture()
		data.required_features.append_array(["water_elements", "ice_elements", "weighted_boxes"])
		data.boxes[1].weight = 2
		if mode != "permanent": data.features[0].turns = 2
		if mode == "anchor": data.features[0].mode = "anchor"
		data.goals[0].position = data.boxes[0].position.duplicate()
		for voxel: Dictionary in data.maps[0].voxels:
			if voxel.position == [3,2,-1]: voxel.kind = "glacier"
		var page: Control = Page.new()
		page.level_definition = data
		root.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await process_frame
		check(page._loaded, "fixture validates " + mode)
		if not page._loaded: page.free(); continue
		page._rules_review = false
		page._tutorial_skipped = true
		var initial: String = Rules.fingerprint(page._session.state)
		var text: String = await hover(page,"a")
		check(not text.contains("粘合组合"), "initial unbonded")
		check(page._session.perform({"type":"glue","direction":"R"}).accepted, "public glue")
		var bonded: String = Rules.fingerprint(page._session.state)
		text = await hover(page,"a")
		check(text.contains("1 箱 · 总重量 1") if mode == "anchor" else text.contains("2 箱 · 总重量 3"), "membership and weight")
		check(text.contains("脚下是冻面") and text.contains("已归位"), "retained anchors")
		check(text.contains("固定胶面") == (mode == "anchor"), "anchor")
		check(text.contains("剩余 2 个有效动作回合") if mode != "permanent" else not text.contains("有效动作回合"), "initial lifetime")
		var args: PackedStringArray = OS.get_cmdline_user_args()
		if mode == "timed" and args.has("--capture"):
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(args[args.find("--capture")+1]) == OK,"save actual glue screenshot")
		if mode != "anchor":
			text = await hover(page,"b")
			check(text.contains("2 箱 · 总重量 3") and text.contains("重量 2"), "second member")
		check(page._session.perform({"type":"move","direction":"D"}).accepted, "clock move")
		var ticking: String = Rules.fingerprint(page._session.state)
		text = await hover(page,"a")
		check(text.contains("剩余 1 个有效动作回合") if mode != "permanent" else not text.contains("有效动作回合"), "countdown")
		check(page._session.perform({"type":"move","direction":"R"}).accepted, "expiry move")
		text = await hover(page,"a")
		check(not text.contains("粘合组合") if mode != "permanent" else text.contains("2 箱 · 总重量 3") and not text.contains("有效动作回合"), "expiry or permanence")
		check(page._session.undo() and Rules.fingerprint(page._session.state) == ticking, "undo expiry full hash")
		text = await hover(page,"a")
		check(text.contains("剩余 1 个有效动作回合") if mode != "permanent" else not text.contains("有效动作回合"), "undo lifetime")
		check(page._session.undo() and Rules.fingerprint(page._session.state) == bonded, "undo countdown full hash")
		check(page._session.undo() and Rules.fingerprint(page._session.state) == initial, "undo creation full hash")
		text = await hover(page,"a")
		check(not text.contains("粘合组合"), "undo clears group")
		page.queue_free()
		await process_frame
	print("INSPECT_GLUE checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
