extends SceneTree
const App = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
var failures: int = 0
var checks: int = 0
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	Harness.isolate_window(self)
	create_timer(45).timeout.connect(func() -> void: quit(2))
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/water_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	app._open_height_demo("water_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "demo route loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var page: Control = app._game
	await capture("initial")
	var initial: String = Rules.fingerprint(page._session.state)
	check(page._board._entities["boxes:water"].get_node("Art").get_meta("family")=="water", "water icon distinct")
	check(page._board._entities["boxes:cargo"].get_node("Art").get_meta("family")!="water", "ordinary crate no water badge")
	await Harness.command(self, page, {"type":"move", "direction":"R"})
	check(page._session.state.cell_overrides.main.get(Vector3i(4,3,0)) == "stone", "contact cools hot step")
	check(page._session.state.boxes.water == Vector3i(3,3,0), "source water box preserved")
	await capture("cooled")
	var cooled: String = Rules.fingerprint(page._session.state)
	var store := Store.new(app.save_directory.path_join("proof"))
	check(store.load_all().ok, "isolated store opens")
	store.entries = [{"id":"water_demo", "definition":page._session.definition}]
	check(store.save_session(0, page._session).ok, "cooled terrain session writes")
	var other := Store.new(app.save_directory.path_join("proof"))
	check(other.load_all().ok, "cooled terrain disk reload")
	other.entries = store.entries.duplicate(true)
	var restored: Dictionary = other.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state) == cooled, "disk replay restores water and terrain")
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(page._session.state) == initial, "undo restores lava and box")
	for direction: String in "RURRDR": await Harness.command(self, page, {"type":"move", "direction":direction})
	check(page._session.state.completed and not page._session.state.failed, "six command witness completes two heights")
	var proof: Dictionary = await Witness.new().create(page._session.definition, page._session.commands)
	check(proof.status == "verified", "public witness verifies")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "demo isolates campaign")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/water-complete.png"))
	app.queue_free()
	await process_frame
	print("WATER_UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WATER UI FAIL: " + label)

func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/water-" + label + ".png"))
