extends SceneTree
const Page = preload("res://scripts/ui/game_page.gd")
const Guide = preload("res://scripts/ui/tutorial_guide.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GUIDANCE FAIL: ", label)

func _initialize() -> void: run.call_deferred()

func settle() -> void:
	await process_frame
	await process_frame

func run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540) if OS.get_cmdline_user_args().has("--minimum") else Vector2i(1280,720)
	root.content_scale_size = root.size
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../.dev-logs/guidance-v2"))
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/catalog.json"))
	for id: String in Guide.LEVEL_RULES:
		var page: Control = Page.new()
		var classic: bool = id.begins_with("boxworld_")
		page.level_definition = Loader.load_file("res://data/levels/" + ("boxworld/" if classic else "") + id + ".json").definition
		page.campaign_mode = true
		page.chapter_title = "经典模式 · BoxWorld" if classic else catalog.chapters[int(id.substr(1,2))-1].title
		page.level_number = 1 if classic else int(id.substr(4,2))
		root.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await settle()
		check(page._loaded, id + " loaded")
		var initial: Rect2 = page._board.get_global_rect()
		check(page._rule_card.visible == (not classic and not Guide.opening_for(page._session.definition).is_empty()), id + " chapter encounters open; classic uses contextual instruction")
		check(initial.size.y > root.size.y * 0.45, id + " board retains space")
		if page._session.definition.required_features.has("automatic_mechanisms"):
			check(not page._controls_hint.text.contains("Enter") and not page._quick_controls.text.contains("Enter"), id + " automatic help has no action confirmation")
			check(not page._controls_hint.text.contains("E爬"), id + " no obsolete climb instruction")
		if page._rule_card.visible:
			check(page._rules_intro.text == Guide.opening_for(page._session.definition), id + " concise opening")
			check(page._rules_intro.get_line_count() <= 5, id + " opening fits without scrolling")
			var heading: Label = page._rule_title
			var text_width: float = heading.get_theme_font("font").get_string_size(heading.text,HORIZONTAL_ALIGNMENT_LEFT,-1,heading.get_theme_font_size("font_size")).x
			check(text_width <= heading.size.x, id + " rule topic is fully readable")
			var scroll: ScrollContainer = page._rules_intro.get_parent()
			check(scroll.get_v_scroll_bar().max_value <= scroll.get_v_scroll_bar().page, id + " short rule body needs no scrolling")
			var board: Control = page._board
			var actor: Vector3i = page._session.state.actors[page._session.state.active_actor_id]
			var actor_point: Vector2 = board.global_position + board._camera.unproject_position(board._world_position(actor))*board.size/Vector2(board._viewport.size)
			check(not page._rule_card.get_global_rect().has_point(actor_point),id + " opening leaves actor visible")
		var before: String = Rules.fingerprint(page._session.state)
		if id in ["c01_01","c03_02"]:
			await Harness.press(self,KEY_E)
			check(page._status.text.contains("方向") if id == "c01_01" else page._status.text.contains("自动"),id + " unnecessary interaction explains actual controls")
			check(Rules.fingerprint(page._session.state) == before,id + " unnecessary interaction changes no state")
		# 卡片不随动作自动消失，也不因拒绝、撤销或略过改变取景。
		if id == "c01_01":
			await Harness.press(self, Harness.screen_key(page,"U"))
			await settle()
			check(page._session.state.move_count == 1, "real movement")
			check(page._rule_card.visible, "opening remains until dismissed")
			check(initial.is_equal_approx(page._board.get_global_rect()), "move rect stable")
			await Harness.press(self, KEY_Z)
			await settle()
			check(Rules.fingerprint(page._session.state) == before, "undo restores state")
			check(initial.is_equal_approx(page._board.get_global_rect()), "undo rect stable")
			page._refresh({"accepted":false,"reason":"blocked_wall"},{"type":"move","direction":"L"})
			await settle()
			check(initial.is_equal_approx(page._board.get_global_rect()), "rejection rect stable")
			page._tutorial_button.pressed.emit()
			await settle()
			check(not page._rule_card.visible and page._lesson.text.is_empty(), "skip teaching")
			check(initial.is_equal_approx(page._board.get_global_rect()), "skip rect stable")
		if not page._rule_card.visible: page._tutorial_button.pressed.emit()
		await settle()
		check(page._rule_card.visible, id + " review accessible")
		check(initial.is_equal_approx(page._board.get_global_rect()), id + " card rect stable")
		check(root.get_visible_rect().encloses(page._rule_card.get_global_rect()), id + " card inside window")
		page._toggle_help()
		await settle()
		check(page._lesson_details.text.contains("本关规则"), id + " full help available")
		check(initial.is_equal_approx(page._board.get_global_rect()), id + " drawer rect stable")
		page._close_drawer()
		if id in ["c01_01","c02_01","c03_02","c05_01"]:
			await RenderingServer.frame_post_draw
			var path: String = "res://../.dev-logs/guidance-v2/" + id + "-" + str(root.size.x) + ".png"
			check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) == OK, "capture " + id)
		check(Rules.fingerprint(page._session.state) == before, id + " guidance read only")
		page.queue_free()
		await settle()
	print("PLAYER_GUIDANCE_UI checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
