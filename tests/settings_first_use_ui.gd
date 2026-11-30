extends SceneTree
const App = preload("res://scenes/main.tscn")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Art = preload("res://scripts/ui/menu_art.gd")
const Harness = preload("res://tests/ui_harness.gd")
var app: Control
var checks: int=0
var failures: int=0
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("SETTINGS_FIRST_USE FAIL: ",label)
func settle() -> void:
	for frame: int in range(4): await process_frame
func click(point: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=point
		event.global_position=point
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		Input.parse_input_event(event)
		await process_frame
	await settle()
func button(text: String) -> Button:
	for node: Node in app.find_children("*","Button",true,false):
		if node.text==text and node.is_visible_in_tree(): return node
	return null
func press_button(text: String) -> void:
	var target: Button=button(text)
	check(target!=null,"button exists "+text)
	if target==null: return
	check(root.get_visible_rect().encloses(target.get_global_rect()),"button fully visible "+text)
	await click(target.get_global_rect().get_center())
func key(code: Key,viewport: Viewport) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=pressed
		event.window_id=root.get_window_id() if root.gui_embed_subwindows else (viewport as Window).get_window_id()
		Input.parse_input_event(event)
		await process_frame
	await settle()
func tabs() -> TabContainer: return app.find_children("*","TabContainer",true,false)[0]
func open_tab(index: int) -> void:
	var bar: TabBar=tabs().get_tab_bar()
	await click(bar.global_position+bar.get_tab_rect(index).get_center())
	check(tabs().current_tab==index,"tab opens "+str(index))
func menu_art() -> Control:
	for node: Node in app.find_children("*","Control",true,false):
		if node.get_script()==Art: return node
	return null
func run() -> void:
	create_timer(65).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size=Vector2i(960,540)
	app=App.instantiate()
	app.save_directory="user://settings_first_use_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await settle()
	# 公共规则准备一个真实通关记录，和另一个可恢复局面。
	var solved:=Session.new()
	solved.configure(app._store.entries[0].definition)
	var report: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	for direction: String in str(report.c01_01.solution).to_upper(): solved.perform({"type":"move","direction":direction})
	check(solved.state.completed and app._store.record_complete(0,solved).ok,"prepare completed record")
	app._open_level(1)
	await settle()
	var resume_hash: String=Rules.fingerprint(app._game._session.state)
	app._show_menu()
	await settle()
	var progress: String=Codec.canonical(app._store.profile)
	await press_button("设置")
	check(app._page_name=="settings","mouse opens settings")
	var sliders: Array[Node]=app.find_children("*","HSlider",true,false)
	var master: HSlider=sliders[0]
	var area: Rect2=master.get_global_rect()
	await click(area.position+Vector2(area.size.x*0.3,area.size.y*0.5))
	await create_timer(0.3).timeout
	check(master.value<50 and is_equal_approx(app._store.settings.master_volume,master.value/100.0),"mouse volume change applies and persists")
	await open_tab(1)
	var options: Array[Node]=app.find_children("*","OptionButton",true,false)
	var resolution: OptionButton=options[1]
	print("SETTINGS_DISPLAY rect=",resolution.get_global_rect()," visible=",resolution.is_visible_in_tree()," disabled=",resolution.disabled," embedded=",root.gui_embed_subwindows)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/settings-first-use-display-960.png"))
	await click(resolution.get_global_rect().get_center())
	print("SETTINGS_POPUP mouse=",resolution.get_popup().visible," focus=",resolution.has_focus())
	check(resolution.get_popup().visible,"resolution popup opens")
	await key(KEY_ESCAPE,resolution.get_popup())
	print("SETTINGS_ESC page=",app._page_name," popup=",resolution.get_popup().visible)
	check(app._page_name=="settings" and not resolution.get_popup().visible,"popup Esc closes only popup")
	await click(resolution.get_global_rect().get_center())
	print("SETTINGS_REOPEN visible=",resolution.get_popup().visible," focus=",resolution.get_popup().get_focused_item()," connections=",resolution.get_popup().get_signal_connection_list("window_input"))
	var attempts: int=0
	while is_instance_valid(resolution) and resolution.get_popup().visible and resolution.get_popup().get_focused_item()!=1 and attempts<6:
		await key(KEY_DOWN,resolution.get_popup())
		attempts+=1
	if is_instance_valid(resolution) and resolution.get_popup().visible:
		print("SETTINGS_FOCUSED ",resolution.get_popup().get_focused_item())
		await key(KEY_ENTER,resolution.get_popup())
	print("SETTINGS_SELECTION page=",app._page_name," saved=",app._store.settings.window_size)
	if app._page_name!="settings":
		check(false,"dropdown keyboard did not leave settings")
		app._show_settings("menu")
		await settle()
	check(app._store.settings.window_size=="960x540" and root.size==Vector2i(960,540),"keyboard selects actual window resolution")
	await open_tab(2)
	await press_button("自由选择关卡")
	await press_button("减少菜单动态")
	check(app._store.settings.free_select and app._store.settings.reduce_motion,"mouse preferences saved")
	await press_button("返回主菜单")
	var art: Control=menu_art()
	var time: float=art._time
	await create_timer(0.15).timeout
	check(art.reduce_motion and is_equal_approx(time,art._time),"reduced menu motion really stops")
	await press_button("设置")
	await press_button("恢复默认设置")
	check(app._store.settings.master_volume==1.0 and app._store.settings.sfx_volume==1.0 and app._store.settings.window_mode=="windowed" and app._store.settings.window_size=="auto" and not app._store.settings.free_select and not app._store.settings.reduce_motion,"mouse restores all actual defaults")
	check(Codec.canonical(app._store.profile)==progress and app._store.is_completed(0),"defaults preserve completion and score")
	var resume: Dictionary=app._store.restore_session()
	check(resume.ok and resume.index==1 and Rules.fingerprint(resume.session.state)==resume_hash,"defaults preserve exact resume")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/settings-first-use-960.png"))
	await press_button("返回主菜单")
	art=menu_art()
	time=art._time
	await create_timer(0.15).timeout
	check(not art.reduce_motion and art._time>time,"default restores menu motion")
	app.queue_free()
	await process_frame
	print("SETTINGS_FIRST_USE checks=",checks," failures=",failures)
	quit(1 if failures else 0)
