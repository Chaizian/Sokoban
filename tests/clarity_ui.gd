extends SceneTree
const Guide = preload("res://scripts/ui/tutorial_guide.gd")
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("CLARITY FAIL: ", label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(60).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	root.size = Vector2i(960,540) if args.has("--minimum") else (Vector2i(1920,1080) if args.has("--1080") else Vector2i(1280,720))
	var phase: String = "before" if args.has("--before") else "after"
	var app: Control = App.instantiate()
	app.save_directory = "user://clarity_" + str(OS.get_process_id())
	root.add_child(app)
	await process_frame
	app._store.settings.free_select = true
	for index: int in range(12):
		app._open_level(index)
		await process_frame
		await process_frame
		var page: Control = app._game
		check(page._rule_card.visible == not Guide.opening_for(page._session.definition).is_empty(), "first-encounter opening only " + str(index))
		check(not page._rule_card.visible or page._rule_card.get_global_rect().end.y <= page.size.y, "rules within window " + str(index))
		check(page._lesson_details.text.contains("本关规则"), "rules remain in help " + str(index))
		var board: Control = page._board
		var internal: Vector2i = board._viewport.size
		var unit: float = board._camera.unproject_position(Vector3.RIGHT).distance_to(board._camera.unproject_position(Vector3.ZERO))
		print("CLARITY_METRIC ", JSON.stringify({"level":page._session.definition.id,"window":[root.size.x,root.size.y],"page":[page.size.x,page.size.y],"board":[board.size.x,board.size.y],"render":[internal.x,internal.y],"logical_tile_x":unit,"density":[board._render_density.x,board._render_density.y],"msaa":board._viewport.msaa_3d}))
		check(board.size.x >= page.size.x * 0.90,"wide board " + str(index))
		check(internal.x >= int(board.size.x*board._render_density.x) and internal.y >= int(board.size.y*board._render_density.y),"native viewport no undersize " + str(index))
		check(page._title.get_global_rect().end.x <= page.size.x and page._pause_button.get_global_rect().end.y <= page.size.y,"title toolbar inside " + str(index))
		if phase == "after" and index == 0: await check_teaching(page)
		var before: String = Rules.fingerprint(page._session.state)
		page._help_toggle.pressed.emit()
		await process_frame
		page._help_toggle.pressed.emit()
		await process_frame
		check(Rules.fingerprint(page._session.state) == before,"help never changes board " + str(index))
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/clarity_%s_%s_%d.png" % [phase,page._session.definition.id,root.size.x]))
	app.queue_free()
	await process_frame
	print("CLARITY_UI checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func check_teaching(page: Control) -> void:
	var start: String = Rules.fingerprint(page._session.state)
	check(page._lesson.text.contains("方向键"),"first cue is movement")
	check(page._controls_hint.text.contains("不能拉") and page._controls_hint.text.contains("R 重开"),"classic help retains no-pull and restart rules")
	page._help_toggle.pressed.emit()
	await Harness.press(self,Harness.screen_key(page,"D"))
	check(Rules.fingerprint(page._session.state)==start,"drawer blocks movement")
	await Harness.press(self,KEY_ESCAPE)
	check(not page._drawer_backdrop.visible and Rules.fingerprint(page._session.state)==start,"drawer Esc closes without action")
	await Harness.press(self,Harness.screen_key(page,"D"))
	check(page._rule_card.visible,"opening remains until player dismisses")
	check(page._lesson.text.contains("箱后"),"walk advances to pushing cue")
	await Harness.press(self,KEY_Z)
	check(not page._lesson.text.contains("方向键") and Rules.fingerprint(page._session.state)==start,"undo does not replay stale move cue")
	await Harness.press(self,Harness.screen_key(page,"R"))
	check(page._lesson.text.contains("Z"),"first push teaches optional undo")
	await Harness.press(self,KEY_Z)
	page._tutorial_button.pressed.emit()
	check(page._lesson.text.is_empty() and not page._rule_card.visible and page._goal_progress.visible,"skip keeps objective")
	page._tutorial_button.pressed.emit()
	check(page._rule_card.visible,"teaching can be redisplayed")
	var box: Vector3i = page._session.state.boxes.box_1
	var point: Vector3 = Vector3(box.x+0.5,box.z+0.65,box.y+0.5)
	var local: Vector2 = page._board._camera.unproject_position(point)*page._board.size/Vector2(page._board._viewport.size)
	page._board._inspect_at(local)
	check(page._inspection_card.visible and page._inspection_title.text=="货箱","hover reads actual box")
	check(Rules.fingerprint(page._session.state)==start,"tutorial inspection no state changes")
	page._show_inspection({})
