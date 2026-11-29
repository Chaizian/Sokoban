extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Style = preload("res://scripts/ui/ui_style.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("DEMO_MENU FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(30).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	var app: Control = App.instantiate()
	app.save_directory="user://demo_menu_"+str(OS.get_process_id())
	root.add_child(app)
	await process_frame
	await process_frame
	check(app._ready_ok and app._store.entries.size()==17,"formal campaign loads")
	check(app.find_child("ChapterPreviews",true,false)==null and app.find_child("MechanismDemos",true,false)==null,"no development menus in normal build")
	var labels: Array[String] = []
	for button: Node in app.find_children("*","Button",true,false): labels.append(button.text)
	check(labels==["继续上次作业","开始挑战","选择关卡","关卡编辑器","设置","退出游戏"],"six production actions only")
	for character: String in "推箱子关卡编辑器保存撤销冰火水磁力0123⇄○△□": check(Style.DISPLAY_FONT.has_char(character.unicode_at(0)),"bundled glyph "+character)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/demo-menu-960.png"))
	app._open_level(0)
	await process_frame
	await process_frame
	for label: Node in app._game._board.find_children("*","Label3D",true,false): check(label.font==Style.DISPLAY_FONT,"world label bundled font")
	check(app._game._rules_intro.get_global_rect().end.y<root.size.y,"opening teaching stays visible")
	app._show_menu()
	app.developer_tools=true
	app._show_menu()
	await process_frame
	check(app.find_child("MechanismDemos",true,false)!=null,"developer tests can explicitly opt in")
	app.queue_free()
	await process_frame
	print("DEMO_MENU checks=",checks," failures=",failures)
	quit(1 if failures else 0)
