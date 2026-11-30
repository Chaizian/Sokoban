extends SceneTree
const App = preload("res://scenes/main.tscn")
const Store = preload("res://scripts/services/campaign_store.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("NAV_POLISH FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(50).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540)
	var directory: String = "user://navigation_polish_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var app: Control = App.instantiate()
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	check(app._store.save_settings({"free_select":true}).ok,"prepare unlocked selection")
	app._open_level(4)
	await process_frame
	app._show_select()
	await process_frame
	await process_frame
	var chosen: Button
	for node: Node in app.find_children("*","Button",true,false):
		if node.text.begins_with("05  "): chosen=node
	check(chosen!=null and chosen.text.contains("\n"),"title and status on separate lines")
	check(chosen!=null and root.gui_get_focus_owner()==chosen,"selection restores current level focus")
	app._open_level(16)
	await process_frame
	app._show_select()
	for frame: int in range(5): await process_frame
	var last: Button=root.gui_get_focus_owner() as Button
	var ancestor: Node=last
	while ancestor!=null and not ancestor is ScrollContainer: ancestor=ancestor.get_parent()
	check(last!=null and last.text.begins_with("17  ") and ancestor is ScrollContainer and ancestor.get_global_rect().encloses(last.get_global_rect()),"restored final-level focus is scrolled into view")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/demo-select-polish-960.png"))
	app._show_settings("menu")
	await process_frame
	var settings_path: String = ProjectSettings.globalize_path(directory.path_join("settings.json"))
	var before: String = FileAccess.get_file_as_string(settings_path)
	var slider: HSlider = app.find_children("*","HSlider",true,false)[0]
	for value: int in range(90,70,-1): slider.value=value
	check(FileAccess.get_file_as_string(settings_path)==before,"slider burst does not write for every intermediate value")
	check(is_equal_approx(AudioServer.get_bus_volume_db(0),linear_to_db(0.71*0.71)),"volume preview immediate")
	await create_timer(0.4).timeout
	var reader := Store.new(directory)
	check(reader.load_all().ok and is_equal_approx(reader.settings.master_volume,0.71),"settled volume persisted")
	slider.value=55
	await Harness.press(self,KEY_ESCAPE)
	check(app._page_name=="menu","escape returns from settings")
	reader=Store.new(directory)
	check(reader.load_all().ok and is_equal_approx(reader.settings.master_volume,0.55),"leaving settings flushes latest volume")
	app._show_settings("menu")
	await process_frame
	slider=app.find_children("*","HSlider",true,false)[0]
	var blocked_path: String=settings_path+".tmp"
	check(DirAccess.make_dir_absolute(blocked_path)==OK,"inject isolated write failure")
	slider.value=45
	await create_timer(0.4).timeout
	var retry: Button
	for node: Node in app.find_children("*","Button",true,false):
		if node.text=="重试保存设置": retry=node
	check(app._store.has_pending() and retry!=null and retry.is_visible_in_tree(),"delayed write failure shows retry immediately")
	var failure_visible: bool=false
	for label: Node in app.find_children("*","Label",true,false):
		if label.is_visible_in_tree() and label.text.contains("设置尚未保存"): failure_visible=true
	check(failure_visible,"delayed failure text visible without rebuilding controls")
	check(DirAccess.remove_absolute(blocked_path)==OK,"remove isolated fault")
	if retry!=null: retry.pressed.emit()
	await process_frame
	reader=Store.new(directory)
	check(reader.load_all().ok and is_equal_approx(reader.settings.master_volume,0.45) and not app._store.has_pending(),"retry saves final preview value")
	app.queue_free()
	await process_frame
	print("NAV_POLISH checks=",checks," failures=",failures)
	quit(1 if failures else 0)
