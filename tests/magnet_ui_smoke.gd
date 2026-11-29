extends SceneTree
const App = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Harness = preload("res://tests/ui_harness.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	Harness.isolate_window(self)
	create_timer(50).timeout.connect(func() -> void: quit(2))
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/magnet_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"):root.size=Vector2i(960,540)
	app._open_height_demo("magnet_demo")
	await process_frame
	await process_frame
	check(app._game!=null and app._game._loaded,"magnet demo loads")
	if app._game==null or not app._game._loaded:
		quit(1)
		return
	var page: Control=app._game
	var initial: String=Rules.fingerprint(page._session.state)
	check(page._board._entities["boxes:metal"].get_node("Art").get_meta("metal"),"metal label visible")
	await Harness.interact(self,page,"U")
	check(page._modal=="action" and page._modal_title.text.contains("磁力"),"context E previews magnet")
	check(Rules.fingerprint(page._session.state)==initial and page._board._last_state.boxes.metal==Vector3i(4,2,0),"preview only moves display")
	await capture("preview")
	await Harness.press(self,KEY_ESCAPE)
	check(Rules.fingerprint(page._session.state)==initial,"cancel unchanged")
	await Harness.command(self,page,{"type":"magnet","direction":"U"})
	check(page._session.state.boxes.metal==Vector3i(4,2,0),"pull nearest metal one cell")
	check(page._session.state.action_count==1 and page._session.state.move_count==0 and page._session.state.push_count==0,"magnet counts one action only")
	var pulled: String=Rules.fingerprint(page._session.state)
	var store:=Store.new(app.save_directory.path_join("proof"))
	check(store.load_all().ok,"isolated store")
	store.entries=[{"id":"magnet_demo","definition":page._session.definition}]
	check(store.save_session(0,page._session).ok,"save magnet command")
	var reload:=Store.new(app.save_directory.path_join("proof"))
	check(reload.load_all().ok,"reload magnet command")
	reload.entries=store.entries.duplicate(true)
	var restored: Dictionary=reload.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state)==pulled,"disk replay restores metal and counters")
	await Harness.press(self,KEY_Z)
	check(Rules.fingerprint(page._session.state)==initial,"undo pull exact")
	await Harness.command(self,page,{"type":"magnet","direction":"U"})
	for direction:String in "RUU":await Harness.command(self,page,{"type":"move","direction":direction})
	var before_push:String=Rules.fingerprint(page._session.state)
	await Harness.command(self,page,{"type":"magnet","direction":"R"})
	check(page._session.state.completed and page._session.state.boxes.metal==Vector3i(4,3,0),"repel into goal")
	var proof:Dictionary=await Witness.new().create(page._session.definition,page._session.commands)
	check(proof.status=="verified","five-command proof verifies")
	await Harness.press(self,KEY_Z)
	check(Rules.fingerprint(page._session.state)==before_push,"undo repel exact")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(),"demo isolates campaign")
	app._open_editor()
	await process_frame
	await process_frame
	var editor:Control=app._editor
	editor._import_path("res://data/demos/explicit_controls_demo.json")
	await process_frame
	check(editor!=null and editor._palette_buttons.size()==33,"27 graphical tools; original magnetic indices preserved")
	for tool:int in [19,20,21]:
		editor._palette_buttons[tool].pressed.emit()
		editor._grid.painted.emit(Vector3i(tool-15,3,0),false)
	check(editor.document.definition.boxes.any(func(b:Dictionary)->bool:return b.get("material")=="metal"),"metal brush paints")
	check(editor.document.definition.features.any(func(f:Dictionary)->bool:return f.get("mode")=="attract"),"attract brush paints")
	check(editor.document.definition.features.any(func(f:Dictionary)->bool:return f.get("mode")=="repel"),"repel brush paints")
	await capture("editor")
	app.queue_free()
	await process_frame
	print("MAGNET_UI: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
func capture(label:String)->void:
	if not OS.get_cmdline_user_args().has("--capture"):return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/magnet-"+label+".png"))
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("MAGNET UI FAIL: "+label)
