extends SceneTree
const App = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Fixture = preload("res://tests/glue_fixture.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Harness.isolate_window(self)
	create_timer(60).timeout.connect(func() -> void: quit(2))
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/glue_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	app._open_height_demo("glue_demo")
	await process_frame
	await process_frame
	check(app._game != null and app._game._loaded, "glue menu route loads")
	if app._game == null or not app._game._loaded:
		quit(1)
		return
	var page: Control = app._game
	var session: RefCounted = page._session
	var reference := Session.new()
	reference.configure(session.definition)
	var initial: String = Rules.fingerprint(session.state)
	await _capture("initial")
	var sequence: Array[Dictionary] = Fixture.commands()
	for index: int in range(sequence.size()):
		var command: Dictionary = sequence[index]
		if index == 6:
			var before: String = Rules.fingerprint(session.state)
			await Harness.interact(self, page, command.direction)
			check(page._modal == "action" and Rules.fingerprint(session.state) == before, "bond preview is read only")
			check(page._board._last_state.glue_groups.size() == 1, "preview shows future group")
			await _capture("preview")
			await Harness.press(self, KEY_ESCAPE)
			check(session.state.glue_groups.is_empty() and Rules.fingerprint(session.state) == before, "cancel restores unbonded boxes")
		await Harness.command(self, page, command)
		var result: Dictionary = reference.perform(command)
		check(result.accepted and Rules.fingerprint(reference.state) == Rules.fingerprint(session.state), "UI public command equivalence %d %s" % [index, command])
		if index in [6, 13, 22]: await _capture(str(index))
		if index == 13:
			check(session.state.boxes.box_2 == Vector3i(6, 3, 1), "unsupported member remains with rigid group")
		if index == 22:
			check(session.state.boxes.box_2 == Vector3i(6, 3, 0) and session.state.glue_groups.is_empty(), "release separates and drops lower cargo")
	check(session.state.completed and not session.state.failed, "glue transport and sorting wins")
	await _capture("completed")
	for command: Dictionary in sequence: await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(session.state) == initial, "whole keyboard undo chain restores initial state")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "mechanism demo isolates campaign records")
	app.queue_free()
	await process_frame
	print("GLUE_UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/glue-" + label + ("-min" if OS.get_cmdline_user_args().has("--minimum") else "") + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GLUE UI FAIL: " + message)
