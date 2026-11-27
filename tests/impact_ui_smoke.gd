extends SceneTree
const App = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Harness.isolate_window(self)
	create_timer(50).timeout.connect(func() -> void: quit(2))
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/impact_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	app._open_height_demo("impact_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "impact demo menu route loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var page: Control = app._game
	var session: RefCounted = page._session
	var initial: String = Rules.fingerprint(session.state)
	await Harness.interact(self, page, "U")
	check(page._modal == "action" and Rules.fingerprint(session.state) == initial, "impact preview does not change live state")
	check(page._board._last_state.cell_overrides.main.get(Vector3i(4, 3, 0)) == "air" and page._board._last_state.rocks.rock == Vector3i(4, 3, 0), "preview shows broken support and resulting collapse")
	check(is_instance_valid(page._board._break_preview), "destruction markers visible in preview")
	await _capture("preview")
	await Harness.press(self, KEY_ESCAPE)
	check(Rules.fingerprint(session.state) == initial and page._board._last_state.rocks.rock.z == 1, "cancel restores terrain and high rock")
	await Harness.command(self, page, {"type": "spring", "direction": "U"})
	check(session.state.boxes.cargo == Vector3i(6, 3, 0) and session.state.rocks.rock == Vector3i(4, 3, 0), "flight destroys support then gravity occupies former route")
	check(session.state.action_count == 1 and session.state.item_use_count == 0, "impact does not cost extra action or bomb")
	var struck: String = Rules.fingerprint(session.state)
	var store := Store.new(app.save_directory.path_join("proof"))
	check(store.load_all().ok, "isolated resume store loads")
	store.entries = [{"id": session.definition.id, "definition": session.definition}]
	check(store.save_session(0, session).ok, "save destroyed voxel and fallen rock")
	var other := Store.new(app.save_directory.path_join("proof"))
	check(other.load_all().ok, "read impact resume from disk")
	other.entries = store.entries.duplicate(true)
	var restored: Dictionary = other.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state) == struck, "disk replay restores complete impact chain")
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(session.state) == initial, "undo restores whole flight terrain and collapse")
	await Harness.command(self, page, {"type": "spring", "direction": "U"})
	check(Rules.fingerprint(session.state) == struck, "impact replay deterministic")
	for direction: String in "RRRRRRUULD": await Harness.command(self, page, {"type": "move", "direction": direction})
	check(session.state.completed and not session.state.failed, "route around landing and deliver")
	var proof: Dictionary = await Witness.new().create(session.definition, session.commands)
	check(proof.status == "verified", "impact commands issue verified share witness")
	if proof.status == "verified": check((await Witness.new().verify(session.definition, proof.witness)).status == "verified", "impact witness verification agrees")
	await _capture("complete")
	var blocked: Dictionary = session.definition.duplicate(true)
	blocked.actors[0].position = [2, 3, 0]
	blocked.boxes[0].position = [3, 3, 0]
	var before: Dictionary = Rules.build_initial_state(blocked)
	var result: Dictionary = Rules.apply_command(blocked, before, {"type": "move", "direction": "R"})
	check(not result.accepted and result.state == before, "ordinary push contact does not destroy support")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "demo isolates campaign")
	app.queue_free()
	await process_frame
	print("IMPACT_UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/impact-" + label + ("-min" if OS.get_cmdline_user_args().has("--minimum") else "") + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("IMPACT UI FAIL: " + message)
