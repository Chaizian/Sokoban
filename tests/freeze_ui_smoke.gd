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
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/freeze_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	app._open_height_demo("freeze_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "demo route loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var page: Control = app._game
	await capture("initial")
	var initial: String = Rules.fingerprint(page._session.state)
	check(page._board._entities["boxes:ice"].get_node("Art").get_meta("family")=="ice", "freeze icon distinct")
	check(page._board._entities["boxes:cargo"].get_node("Art").get_meta("family")!="ice", "ordinary crate no freeze badge")
	await Harness.command(self, page, {"type":"move", "direction":"D"})
	check(page._session.state.cell_overrides.main.get(Vector3i(4,3,-1)) == "glacier", "contact freezes water voxel")
	check(page._session.state.boxes.ice == Vector3i(3,3,-1), "source freeze box preserved")
	check(page._session.state.boxes.cargo == Vector3i(5,3,0), "freezing does not move stationary cargo")
	await capture("cooled")
	var cooled: String = Rules.fingerprint(page._session.state)
	var store := Store.new(app.save_directory.path_join("proof"))
	check(store.load_all().ok, "isolated store opens")
	store.entries = [{"id":"freeze_demo", "definition":page._session.definition}]
	check(store.save_session(0, page._session).ok, "cooled terrain session writes")
	var other := Store.new(app.save_directory.path_join("proof"))
	check(other.load_all().ok, "cooled terrain disk reload")
	other.entries = store.entries.duplicate(true)
	var restored: Dictionary = other.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state) == cooled, "disk replay restores freeze and terrain")
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(page._session.state) == initial, "undo restores frozen support and box")
	for direction: String in "DRRRDLLL": await Harness.command(self, page, {"type":"move", "direction":direction})
	check(page._session.state.completed and not page._session.state.failed, "freeze then slide onto low box completes")
	var proof: Dictionary = await Witness.new().create(page._session.definition, page._session.commands)
	check(proof.status == "verified", "public witness verifies")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "demo isolates campaign")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/freeze-complete.png"))
	var conflict: Dictionary = page._session.definition.duplicate(true)
	conflict.required_features = ["voxel_grid", "voxel_height", "fire_elements", "ice_elements"]
	for voxel: Dictionary in conflict.maps[0].voxels:
		if int(voxel.position[0]) == 5 and int(voxel.position[1]) == 3 and int(voxel.position[2]) == -1: voxel.position = [5,3,-2]
	var hot: Dictionary = conflict.boxes[0].duplicate(true)
	hot.id = "hot"
	hot.position = [5,3,-1]
	hot.element = "fire"
	conflict.boxes.append(hot)
	var hot_goal: Dictionary = conflict.goals[0].duplicate(true)
	hot_goal.id = "hot_goal"
	hot_goal.position = [5,3,-1]
	conflict.goals.append(hot_goal)
	var checked: Dictionary = load("res://scripts/core/level_loader.gd").validate(conflict)
	if not checked.ok: printerr(checked.errors)
	page.level_definition = conflict
	page._load_level()
	check(page._loaded, "conflict fixture loads")
	await Harness.command(self, page, {"type":"move", "direction":"D"})
	check(not page._session.state.cell_overrides.main.has(Vector3i(4,3,-1)), "fire ice conflict keeps pond unchanged")
	check(page._status.text.contains("相消"), "conflict visible in player feedback")
	await capture("conflict")
	app._open_editor()
	await process_frame
	await process_frame
	var editor: Control = app._editor
	check(editor != null and editor._palette_buttons.size() == 33, "graphical editor opens with freeze tools")
	editor._palette_buttons[18].pressed.emit()
	editor._grid.painted.emit(Vector3i(4, 3, 0), false)
	check(editor.document.definition.boxes.back().get("element") == "ice", "freeze card binds real painting")
	editor._palette_buttons[17].pressed.emit()
	editor._grid.painted.emit(Vector3i(5, 3, 0), false)
	check(editor.document.definition.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [5,3,0] and v.kind == "pond"), "pond card binds real painting")
	await capture("editor")
	app.queue_free()
	await process_frame
	print("FREEZE_UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FREEZE UI FAIL: " + label)

func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/freeze-" + label + ".png"))
