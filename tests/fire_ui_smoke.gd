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
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/fire_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	app._open_height_demo("fire_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "demo route loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var page: Control = app._game
	await capture("initial")
	var initial: String = Rules.fingerprint(page._session.state)
	check(page._board._entities["boxes:fire"].get_node("Art").get_meta("family")=="fire", "fire icon distinct")
	check(page._board._entities["boxes:cargo"].get_node("Art").get_meta("family")!="fire", "ordinary crate no fire badge")
	await Harness.command(self, page, {"type":"move", "direction":"R"})
	check(page._session.state.cell_overrides.main.get(Vector3i(3,3,0)) == "air", "contact melts frozen support")
	check(page._session.state.boxes.fire == Vector3i(3,2,0), "source fire box preserved")
	check(page._session.state.boxes.cargo == Vector3i(3,3,0), "melted support drops cargo immediately")
	await capture("cooled")
	var cooled: String = Rules.fingerprint(page._session.state)
	var store := Store.new(app.save_directory.path_join("proof"))
	check(store.load_all().ok, "isolated store opens")
	store.entries = [{"id":"fire_demo", "definition":page._session.definition}]
	check(store.save_session(0, page._session).ok, "cooled terrain session writes")
	var other := Store.new(app.save_directory.path_join("proof"))
	check(other.load_all().ok, "cooled terrain disk reload")
	other.entries = store.entries.duplicate(true)
	var restored: Dictionary = other.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state) == cooled, "disk replay restores fire and terrain")
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(page._session.state) == initial, "undo restores frozen support and box")
	for direction: String in "RDRR": await Harness.command(self, page, {"type":"move", "direction":direction})
	check(page._session.state.completed and not page._session.state.failed, "four command witness completes collapse delivery")
	var proof: Dictionary = await Witness.new().create(page._session.definition, page._session.commands)
	check(proof.status == "verified", "public witness verifies")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "demo isolates campaign")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/fire-complete.png"))
	app._open_editor()
	await process_frame
	await process_frame
	var editor: Control = app._editor
	check(editor != null and editor._palette_buttons.size() == 33, "graphical editor opens with fire tools")
	editor._palette_buttons[16].pressed.emit()
	editor._grid.painted.emit(Vector3i(4, 3, 0), false)
	check(editor.document.definition.boxes.back().get("element") == "fire", "fire card binds real painting")
	editor._palette_buttons[15].pressed.emit()
	editor._grid.painted.emit(Vector3i(5, 3, 0), false)
	check(editor.document.definition.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == [5,3,0] and v.kind == "frost"), "frost card binds real painting")
	await capture("editor")
	app.queue_free()
	await process_frame
	print("FIRE_UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIRE UI FAIL: " + label)

func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/fire-" + label + ".png"))
