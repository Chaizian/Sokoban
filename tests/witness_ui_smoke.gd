extends SceneTree
const Page = preload("res://scripts/editor/editor_page.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Harness.isolate_window(self)
	create_timer(40).timeout.connect(func() -> void: quit(2))
	var page := Page.new()
	page.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/witness_ui_%d" % Time.get_ticks_usec())
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.get_cmdline_user_args().has("--minimum"): root.size = Vector2i(960, 540)
	await process_frame
	var data: Dictionary = Loader.load_file("res://data/demos/ice_demo.json").definition
	data.goals[1].position = [6, 3, 0]
	check(page.document.load_definition(data).ok, "load one-turn ice puzzle")
	page._refresh()
	var draft: String = Codec.canonical(page.document.export_definition())
	page._play_draft()
	await process_frame
	await Harness.command(self, page._game, {"type": "move", "direction": "R"})
	for index: int in range(100):
		if not page._proof_panel._busy: break
		await process_frame
	check(page._game._session.state.completed and not page._proof_panel._proof.is_empty(), "successful play issues verified witness")
	page._return_from_play()
	await process_frame
	check(Codec.canonical(page.document.export_definition()) == draft, "proof capture preserves editor draft")
	page._save_level()
	var saved: Dictionary = Loader.load_file(page.save_directory.path_join("levels").path_join(data.id + ".json"))
	check(saved.ok and saved.definition.has("witness"), "local playable save persists verified proof")
	check(not page.document.is_dirty(), "proof metadata does not leave saved draft dirty")
	var path: String = page.save_directory.path_join("shared.json")
	page._export_path(path)
	var loaded: Dictionary = Loader.load_file(path)
	check(loaded.ok and loaded.definition.has("witness"), "export carries verified solution")
	page._proof_panel._proof = {}
	page._import_path(path)
	check(page._proof_panel._proof.is_empty(), "imported proof is not trusted automatically")
	await page._proof_panel._verify_embedded()
	check(not page._proof_panel._proof.is_empty(), "imported proof verifies by common rules")
	draft = Codec.canonical(page.document.export_definition())
	page._proof_panel._replay()
	await process_frame
	check(is_instance_valid(page._replay_view) and page._replay_view._index == 0, "readonly replay opens at initial state")
	page._replay_view._next()
	check(page._replay_view._session.state.completed and page._replay_view._index == 1, "replay executes witnessed command")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(page.save_directory.path_join("replay.png"))
	page._replay_view._previous()
	check(not page._replay_view._session.state.completed and page._replay_view._index == 0, "replay can step backward")
	page._replay_view.closed.emit()
	await process_frame
	check(Codec.canonical(page.document.export_definition()) == draft and page._scroll.visible, "replay return preserves original draft")
	page.document.place(Vector3i(4, 4, 0), "wall")
	page._refresh()
	check(page._proof_panel._proof.is_empty() and not page._proof_panel.attach(page.document.export_definition()).has("witness"), "changed layout strips stale witness from export")
	page._proof_panel.capture(data, [{"type": "move", "direction": "R"}])
	page.queue_free()
	await process_frame
	await process_frame
	await process_frame
	check(not is_instance_valid(page), "leaving while validation pending releases editor")
	print("WITNESS_UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WITNESS UI FAIL: " + message)
