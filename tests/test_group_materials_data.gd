extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
const Document = preload("res://scripts/editor/editor_document.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
const Fixture = preload("res://tests/materials_fixture.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(60).timeout.connect(func() -> void: quit(2))
	for id: String in ["group_surfaces_demo", "timed_glue_demo"]:
		var loaded: Dictionary = Loader.load_file("res://data/demos/" + id + ".json")
		check(loaded.ok, id + " valid")
		if not loaded.ok: continue
		var sequence: Array[Dictionary] = Fixture.surface_commands() if id == "group_surfaces_demo" else Fixture.timed_commands()
		var session := Session.new()
		session.configure(loaded.definition)
		var hashes: Array[String] = [Rules.fingerprint(session.state)]
		var directory: String = ProjectSettings.globalize_path("res://../.dev-logs/materials_store_%s_%d" % [id, Time.get_ticks_usec()])
		var store := Store.new(directory)
		check(store.load_all().ok, "fresh isolated store")
		store.entries = [{"id": id, "definition": loaded.definition}]
		for index: int in range(sequence.size()):
			var result: Dictionary = session.perform(sequence[index])
			check(result.accepted and not session.state.failed, "%s action%d %s reason=%s" % [id, index, sequence[index], result.reason])
			if not result.accepted: break
			hashes.append(Rules.fingerprint(session.state))
			if id == "timed_glue_demo" and index in [6, 13, 14]:
				check(store.save_session(0, session).ok, "persist timer state")
				var other := Store.new(directory)
				check(other.load_all().ok, "reload saved clock")
				other.entries = store.entries.duplicate(true)
				var restored: Dictionary = other.restore_session()
				check(restored.ok and Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "disk resume replays exact remaining turns and groups")
			if id == "timed_glue_demo" and index == 6: check(session.state.glue_groups.box_1.turns_left == 9, "new timed group keeps full initial duration")
			if id == "timed_glue_demo" and index == 15: check(session.state.glue_groups.is_empty() and session.state.boxes.box_2.z == 0, "expiry splits and settles after transport")
		check(session.state.completed, id + " full witness wins")
		var issued: Dictionary = await Witness.new().create(loaded.definition, sequence)
		check(issued.status == "verified", id + " solution proof issues")
		if issued.status == "verified": check((await Witness.new().verify(loaded.definition, issued.witness)).status == "verified", "solution proof verifies by same clock and group rules")
		for index: int in range(hashes.size() - 2, -1, -1): check(session.undo() and Rules.fingerprint(session.state) == hashes[index], "whole state undo " + str(index))
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	check(doc.place(Vector3i(4, 3, 0), "glue", "R", 3, 1, "pair_a", "bond", 3).ok and doc.definition.features[0].turns == 3, "brush creates timed glue")
	var saved: Dictionary = doc.export_definition()
	var copy := Document.new()
	check(copy.load_draft(JSON.parse_string(JSON.stringify(saved))).ok and Rules.Codec.canonical(copy.export_definition()) == Rules.Codec.canonical(saved), "timed draft JSON roundtrip")
	doc.place(Vector3i(4, 3, 0), "glue", "R", 3, 1, "pair_a", "bond", 5)
	check(doc.undo() and doc.definition.features[0].turns == 3 and doc.redo() and doc.definition.features[0].turns == 5, "duration edit undo redo")
	doc.place(Vector3i(4, 3, 0), "glue", "R", 3, 1, "pair_a", "bond", 0)
	check(not doc.definition.features[0].has("turns"), "zero brush writes permanent legacy format")
	for value: Variant in [-1, 10, 1.5, "3", true]:
		var bad: Dictionary = saved.duplicate(true)
		bad.features[0].turns = value
		check(not Loader.validate(bad).ok and not copy.load_draft(bad).ok, "bad glue duration rejected " + str(value))
	var page := Page.new()
	page.save_directory = "user://timer_editor_%d" % Time.get_ticks_usec()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	await process_frame
	# 旧限回合胶样本必须显式采用旧规则，不继承自动胶默认值。
	page.document.new_level(9, 7, false, false, false)
	page._refresh()
	page._palette_buttons[12].pressed.emit()
	page._glue_turns.value = 4
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	check(page.document.definition.features[0].turns == 4, "real editor duration widget reaches brush")
	if OS.get_cmdline_user_args().has("--capture"):
		await process_frame
		await RenderingServer.frame_post_draw
		var target: String = ProjectSettings.globalize_path("res://../.dev-logs/timed-glue-editor.png")
		check(root.get_texture().get_image().save_png(target) == OK, "editor screenshot saved")
	page.queue_free()
	await process_frame
	print("GROUP_MATERIALS_DATA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MATERIALS DATA FAIL: " + message)
