extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
var page: Control

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PLAY_POLISH FAIL: ", label)

func _initialize() -> void: run.call_deferred()

func settle() -> void:
	await process_frame
	await process_frame

func click_at(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame

func capture(label: String) -> void:
	await create_timer(0.3).timeout
	await settle()
	await RenderingServer.frame_post_draw
	var folder: String = ProjectSettings.globalize_path("res://../.dev-logs/demo-play-polish")
	DirAccess.make_dir_recursive_absolute(folder)
	check(root.get_texture().get_image().save_png(folder.path_join(label + "-" + str(root.size.x) + ".png")) == OK, "capture " + label)
	check(root.get_visible_rect().encloses(page._modal_body.get_parent().get_parent().get_global_rect()), label + " card inside window")
	for button: Node in page._overlay.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			check(root.get_visible_rect().encloses(button.get_global_rect()), label + " button inside: " + button.text)

func run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540) if OS.get_cmdline_user_args().has("--minimum") else Vector2i(1280,720)
	var app: Control = App.instantiate()
	app.save_directory = "user://demo_play_polish_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await settle()
	app._open_level(0)
	await settle()
	for node: Node in app.find_children("*", "Control", true, false):
		if node.get_script() == Harness.GamePage: page = node
	check(page != null, "real campaign page")
	var board_rect: Rect2 = page._board.get_global_rect()
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var folder: String = ProjectSettings.globalize_path("res://../.dev-logs/demo-play-polish")
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder.path_join("play-" + str(root.size.x) + ".png"))
	await Harness.press(self, Harness.screen_key(page,"U"))
	var before: String = Rules.fingerprint(page._session.state)
	await Harness.press(self, KEY_ESCAPE)
	check(page._modal == "pause", "escape pauses")
	check(root.gui_get_focus_owner() == page._primary_button, "pause focuses continue")
	await capture("pause")
	await click_at(page._help_toggle.get_global_rect().get_center())
	check(not page._drawer_backdrop.visible and page._modal == "pause", "overlay blocks background mouse")
	await Harness.press(self, KEY_TAB)
	check(root.gui_get_focus_owner() == page._secondary_button, "tab selects restart")
	await Harness.press(self, KEY_ENTER)
	check(page._modal == "restart", "focused restart activates")
	check(root.gui_get_focus_owner() == page._primary_button, "restart retains Enter confirmation")
	await capture("restart")
	await Harness.press(self, KEY_TAB)
	await Harness.press(self, KEY_ENTER)
	check(page._modal == "pause", "cancel restores pause")
	await Harness.press(self, KEY_UP)
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(page._session.state) == before, "modal keys never move or undo board")
	for i: int in range(12):
		await Harness.press(self, KEY_TAB)
		check(root.gui_get_focus_owner() != null and page._overlay.is_ancestor_of(root.gui_get_focus_owner()), "focus trapped")
	await Harness.press(self, KEY_ESCAPE)
	check(page._modal.is_empty(), "escape resumes")
	await Harness.press(self, KEY_H)
	check(page._modal == "hint", "H opens hint")
	await capture("hint")
	await click_at(page._secondary_button.get_global_rect().get_center())
	check(page._modal_title.text.contains("2/3"), "mouse requests next hint")
	await Harness.press(self, KEY_ESCAPE)
	check(page._modal.is_empty(), "hint returns via escape")
	check(board_rect.is_equal_approx(page._board.get_global_rect()), "overlays retain board rect")
	await Harness.press(self, KEY_R)
	await Harness.press(self, KEY_ESCAPE)
	check(Rules.fingerprint(page._session.state) == before, "restart escape preserves full state")
	await Harness.press(self, KEY_R)
	# Keep the established R -> Enter confirmation shortcut.
	await Harness.press(self, KEY_ENTER)
	check(page._session.state.move_count == 0, "explicit confirmation restarts")
	var reports: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	for direction: String in str(reports["c01_01"].solution).to_upper():
		await Harness.press(self, Harness.screen_key(page, direction))
	check(page._session.state.completed and page._modal == "completed", "real solution reaches settlement")
	await capture("completed")
	check(root.gui_get_focus_owner() == page._primary_button, "settlement focuses next")
	# Continue through the real navigation signal with keyboard, not direct routing.
	for i: int in range(8):
		var focused: Control = root.gui_get_focus_owner()
		if focused is Button and focused.text == "返回选关": break
		await Harness.press(self, KEY_TAB)
	await Harness.press(self, KEY_ENTER)
	await settle()
	check(app._page_name == "select", "keyboard returns to selection")
	await Harness.press(self, KEY_ESCAPE)
	check(app._page_name == "menu", "selection escape returns to menu")
	app.queue_free()
	await settle()
	print("DEMO_PLAY_POLISH checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
