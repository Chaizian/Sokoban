extends SceneTree
const App=preload("res://scenes/main.tscn")
const Harness=preload("res://tests/ui_harness.gd")
var checks: int=0
var failures: int=0
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("WINDOW_GEOMETRY FAIL: ",label)
func settle() -> void:
	for frame: int in range(8): await process_frame
func frame_rect() -> Rect2i:
	return Rect2i(DisplayServer.window_get_position_with_decorations(),DisplayServer.window_get_size_with_decorations())
func run() -> void:
	create_timer(40).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	var original_size: Vector2i=root.size
	var original_position: Vector2i=root.position
	root.size=Vector2i(960,540)
	var app: Control=App.instantiate()
	app.save_directory="user://window_geometry_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await settle()
	var usable: Rect2i=DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	root.position=usable.position+Vector2i(400,150)
	app._show_settings("menu")
	await settle()
	app._save_setting("window_size","1920x1080")
	await settle()
	print("WINDOW_GEOMETRY usable=",usable," frame=",frame_rect()," client=",root.size," pos=",root.position)
	check(usable.encloses(frame_rect()),"enlarged decorated window stays inside usable screen")
	check(root.size.x>=960 and root.size.y>=540,"minimum playable size maintained")
	app._save_setting("window_size","960x540")
	await settle()
	check(root.size==Vector2i(960,540) and usable.encloses(frame_rect()),"smaller exact size fits too")
	# 短时检查模式往返，完成后恢复测试窗口原始大小与位置。
	app._save_setting("window_mode","fullscreen")
	await settle()
	print("WINDOW_FULLSCREEN node_mode=",root.mode," server_mode=",DisplayServer.window_get_mode()," client=",root.size)
	check(root.mode==Window.MODE_FULLSCREEN and DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN,"fullscreen mode reflected by both node and server")
	app._show_settings("menu")
	await settle()
	check(app.find_children("*","OptionButton",true,false)[1].disabled,"fullscreen disables window-size choice")
	app._save_setting("window_mode","windowed")
	await settle()
	check(root.mode==Window.MODE_WINDOWED and usable.encloses(frame_rect()),"return from fullscreen restores fitted window")
	app._show_settings("menu")
	await settle()
	check(not app.find_children("*","OptionButton",true,false)[1].disabled,"windowed re-enables size choice")
	app.queue_free()
	await process_frame
	root.size=original_size
	root.position=original_position
	print("WINDOW_GEOMETRY checks=",checks," failures=",failures)
	quit(1 if failures else 0)
