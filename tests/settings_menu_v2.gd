extends SceneTree
const App = preload("res://scenes/main.tscn")
const Store = preload("res://scripts/services/campaign_store.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("SETTINGS_V2 FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(30).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	var directory: String = "user://settings_v2_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path: String = directory.path_join("settings.json")
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema_version":1,"master_volume":0.6,"free_select":true,"reduce_motion":true,"window_mode":"windowed"}))
	file.close()
	var store := Store.new(directory)
	check(store.load_all().ok and store.settings.schema_version==2,"old settings migrate")
	check(store.settings.master_volume==0.6 and store.settings.free_select and store.settings.sfx_volume==1.0 and store.settings.window_size=="auto","old choices retained; new defaults")
	check(store.save_settings({"sfx_volume":0.3,"window_size":"1280x720"}).ok,"new settings save")
	check(JSON.parse_string(FileAccess.get_file_as_string(path+".bak")).schema_version==1,"legacy source remains backup")
	var app: Control = App.instantiate()
	app.save_directory=directory
	root.add_child(app)
	await process_frame
	root.size=Vector2i(960,540)
	app._show_menu()
	await process_frame
	await process_frame
	for label: Node in app.find_children("*","Label",true,false): check(not label.text.contains("已完成") and not label.text.contains("制作"),"menu shows no progress/development copy")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/menu-v2-960.png"))
	app._show_select()
	await process_frame
	for button: Node in app.find_children("*","Button",true,false): check(not button.text.contains("设置"),"selection has no settings route")
	app._show_settings("menu")
	await process_frame
	await process_frame
	check(app.find_children("*","HSlider",true,false).size()==2,"two effective volume controls")
	check(app.find_children("*","OptionButton",true,false).size()==2,"mode and window resolution controls")
	app._save_setting("sfx_volume",0.5)
	check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")),linear_to_db(0.25)),"effects volume applies")
	app._save_setting("window_size","960x540")
	check(root.size==Vector2i(960,540),"window size applies")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/settings-v2-960.png"))
	var reader := Store.new(directory)
	check(reader.load_all().ok and reader.settings.sfx_volume==0.5 and reader.settings.window_size=="960x540","settings persist")
	check(not reader.save_settings({"sfx_volume":2}).ok and not reader.save_settings({"window_size":"1x1"}).ok,"invalid values reject")
	app.queue_free()
	await process_frame
	print("SETTINGS_V2 checks=",checks," failures=",failures)
	quit(1 if failures else 0)
