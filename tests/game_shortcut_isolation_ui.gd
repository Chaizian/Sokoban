extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int=0
var failures: int=0
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("GAME_SHORTCUTS FAIL: ",label)
func modified(code: Key,modifier: String) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.ctrl_pressed=modifier=="ctrl"
		event.alt_pressed=modifier=="alt"
		event.meta_pressed=modifier=="meta"
		event.pressed=pressed
		Input.parse_input_event(event)
		await process_frame
func run() -> void:
	create_timer(50).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	var app: Control=App.instantiate()
	app.save_directory="user://game_shortcuts_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	for modifier: String in ["ctrl","alt","meta"]:
		for code: Key in [KEY_W,KEY_E,KEY_R]:
			app._open_level(0)
			await process_frame
			var before: String=Rules.fingerprint(app._game._session.state)
			await modified(code,modifier)
			check(Rules.fingerprint(app._game._session.state)==before and app._game._modal.is_empty(),"modified key cannot move/interact/restart "+modifier+str(code))
	app._open_level(0)
	await process_frame
	var initial: String=Rules.fingerprint(app._game._session.state)
	await Harness.press(self,Harness.screen_key(app._game,"U"))
	check(Rules.fingerprint(app._game._session.state)!=initial,"unmodified direction still moves")
	await modified(KEY_Z,"ctrl")
	check(Rules.fingerprint(app._game._session.state)==initial,"CtrlZ retains undo alias")
	await Harness.press(self,KEY_ESCAPE)
	await modified(KEY_ENTER,"ctrl")
	check(app._game._modal=="pause" and Rules.fingerprint(app._game._session.state)==initial,"modified enter cannot confirm a modal")
	await Harness.press(self,KEY_ESCAPE)
	app.queue_free()
	await process_frame
	print("GAME_SHORTCUTS checks=",checks," failures=",failures)
	quit(1 if failures else 0)
