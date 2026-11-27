extends SceneTree
const App = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Fixture = preload("res://tests/materials_fixture.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Harness.isolate_window(self)
	create_timer(60).timeout.connect(func() -> void: quit(2))
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/materials_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	for id: String in ["group_surfaces_demo", "timed_glue_demo"]:
		app._open_height_demo(id)
		await process_frame
		await process_frame
		check(app._game != null and app._game._loaded, id + " menu route loads")
		if app._game == null or not app._game._loaded:
			quit(1)
			return
		var page: Control = app._game
		var reference := Session.new()
		reference.configure(page._session.definition)
		var sequence: Array[Dictionary] = Fixture.surface_commands() if id == "group_surfaces_demo" else Fixture.timed_commands()
		for index: int in range(sequence.size()):
			var before: String = Rules.fingerprint(page._session.state)
			if (id == "timed_glue_demo" and index == 6) or (id == "group_surfaces_demo" and index == 7):
				await Harness.interact(self, page, sequence[index].direction)
				check(page._modal == "action" and Rules.fingerprint(page._session.state) == before, "preview leaves live clock and group unchanged")
				if id == "timed_glue_demo": check(page._board._last_state.glue_groups.box_1.turns_left == 9, "preview shows configured initial clock")
				else: check(page._board._last_state.boxes.a == Vector3i(8, 2, 0) and page._board._last_state.boxes.b == Vector3i(8, 3, 0), "preview shows rigid launch ice portal destination")
				await Harness.press(self, KEY_ESCAPE)
				check(Rules.fingerprint(page._session.state) == before, "cancel preview does not tick")
			await Harness.command(self, page, sequence[index])
			var result: Dictionary = reference.perform(sequence[index])
			check(result.accepted and Rules.fingerprint(reference.state) == Rules.fingerprint(page._session.state), "%s actual control command%d matches public rules" % [id, index])
			if not result.accepted:
				quit(1)
				return
			if id == "timed_glue_demo" and index == 6:
				var held: String = Rules.fingerprint(page._session.state)
				await Harness.press(self, KEY_ESCAPE)
				await Harness.press(self, KEY_ESCAPE)
				await Harness.press(self, Harness.screen_key(page, "U"))
				check(Rules.fingerprint(page._session.state) == held, "pause and rejected wall movement do not tick clock")
			if id == "timed_glue_demo" and index == 13:
				check(page._stats.text.contains("2回合"), "HUD displays remaining turns")
				await _capture(id + "-held")
			if id == "timed_glue_demo" and index == 15:
				check(page._session.state.glue_groups.is_empty() and page._session.state.boxes.box_2.z == 0, "expiry removes links and settles unsupported member")
				await Harness.press(self, KEY_Z)
				check(Rules.fingerprint(page._session.state) == before and page._session.state.glue_groups.box_1.turns_left == 1, "undo restores last turn and overhang")
				await Harness.command(self, page, sequence[index])
				check(Rules.fingerprint(page._session.state) == Rules.fingerprint(reference.state), "redo expiry deterministic")
		check(page._session.state.completed and not page._session.state.failed, id + " complete")
		await _capture(id + "-complete")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(), "demos do not change campaign")
	app.queue_free()
	await process_frame
	print("GROUP_MATERIALS_UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/" + label + ("-min" if OS.get_cmdline_user_args().has("--minimum") else "") + ".png"))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GROUP MATERIALS UI FAIL: " + message)
