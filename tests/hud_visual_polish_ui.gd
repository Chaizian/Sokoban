extends SceneTree
const Page = preload("res://scripts/ui/game_page.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("HUD FAIL: ", label)
func settle() -> void:
	await process_frame
	await process_frame
func capture(page: Control, label: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	var folder: String = ProjectSettings.globalize_path("res://../.dev-logs/hud-visual-polish")
	DirAccess.make_dir_recursive_absolute(folder)
	check(root.get_texture().get_image().save_png(folder.path_join(label + "_%d.png" % root.size.x)) == OK, "capture " + label)
	var screen := Rect2(Vector2.ZERO, Vector2(root.size))
	for item: Control in [page._title, page._stats, page._goal_progress, page._pause_button, page._tutorial_button, page._board]:
		check(screen.encloses(item.get_global_rect()), label + " visible bounds")
	for button: Node in page._overlay.find_children("*", "Button", true, false):
		if button.is_visible_in_tree(): check(screen.encloses(button.get_global_rect()), label + " modal bounds")
func run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540) if OS.get_cmdline_user_args().has("--minimum") else Vector2i(1280,720)
	root.content_scale_size = root.size
	for id: String in ["c01_01", "c04_03"]:
		var page: Control = Page.new()
		page.campaign_mode = true
		page.chapter_title = "第一章 · 仓库作业" if id == "c01_01" else "第四章 · 元素回廊"
		page.level_number = 1 if id == "c01_01" else 3
		page.level_definition = Loader.load_file("res://data/levels/" + id + ".json").definition
		root.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await settle()
		var board: Rect2 = page._board.get_global_rect()
		print("HUD_METRIC ", id, " window=",root.size," board=",board)
		check(board.size.x >= root.size.x - 32 and board.size.y >= root.size.y - 240, "board retains space")
		check(not page._stats.get_global_rect().intersects(page._title.get_global_rect()), "title stats separated")
		check(page._goal_progress.get_global_rect().end.y <= board.position.y, "goal above board")
		check(page._pause_button.get_global_rect().position.y >= board.end.y, "toolbar below board")
		await capture(page,id + "_teaching")
		var scroll: ScrollContainer = page._rules_intro.get_parent()
		check(scroll.get_v_scroll_bar().max_value <= scroll.get_v_scroll_bar().page, "short opening needs no scroll")
		var original: String = page._rules_intro.text
		page._rules_intro.text = original.repeat(8)
		await settle()
		check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "long rules still scroll")
		check(page._board.get_global_rect() == board, "long rules retain board")
		page._rules_intro.text = original
		await settle()
		for button: Node in page._rule_card.find_children("*", "Button", true, false):
			button.grab_focus()
		for pressed: bool in [true, false]:
			var accept := InputEventKey.new()
			accept.keycode = KEY_ENTER
			accept.physical_keycode = KEY_ENTER
			accept.pressed = pressed
			Input.parse_input_event(accept)
			await process_frame
		check(not page._rule_card.visible, "keyboard dismisses rules")
		page._tutorial_button.pressed.emit()
		await settle()
		page._tutorial_button.pressed.emit()
		await settle()
		check(page._board.get_global_rect() == board,"teaching toggle retains board")
		await capture(page,id + "_normal")
		page._tutorial_button.pressed.emit()
		await Harness.press(self,Harness.screen_key(page,"D"))
		check(page._board.get_global_rect() == board,"first movement retains board")
		page._toggle_pause()
		await capture(page,id + "_pause")
		var count: int = page._session.state.move_count
		await Harness.press(self,Harness.screen_key(page,"R"))
		check(page._session.state.move_count == count,"pause isolates movement")
		page._toggle_pause()
		page._show_modal("completed","挑战完成","所有货箱已归位。","下一关","撤销一步")
		await capture(page,id + "_completed")
		page.queue_free()
		await process_frame
	print("HUD_VISUAL_POLISH checks=",checks," failures=",failures)
	quit(1 if failures else 0)
