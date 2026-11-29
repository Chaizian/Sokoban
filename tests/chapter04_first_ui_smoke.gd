extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Witness = preload("res://scripts/editor/solution_witness.gd")
var preview_id: String = "chapter04_first_preview"
var report_path: String = "res://tests/fixtures/chapter04_revision1/c04_01-witness.json"
var capture_prefix: String = "ch04-first"
var require_conflict_feedback: bool = false
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	Harness.isolate_window(self)
	create_timer(80).timeout.connect(func() -> void: quit(2))
	var app: Control = App.instantiate()
	app.developer_tools = true
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/ch04_ui_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	await process_frame
	if OS.get_cmdline_user_args().has("--minimum"): root.size=Vector2i(960,540)
	var demos: Control = app.find_child("MechanismDemos",true,false)
	check(demos!=null and not demos.visible,"mechanism menu collapsed")
	for node:Node in app.find_children("*","Button",true,false):
		if node.text=="机制演示（展开 / 收起）":
			node.pressed.emit()
			check(demos.visible,"expand demos")
			node.pressed.emit()
			check(not demos.visible,"collapse demos")
	var previews:Control=app.find_child("ChapterPreviews",true,false)
	check(previews!=null and not previews.visible,"chapter previews collapsed")
	for node:Node in app.find_children("*","Button",true,false):
		if node.text=="第四章先行体验（展开 / 收起）":
			node.pressed.emit()
			check(previews.visible,"expand chapter previews")
			node.pressed.emit()
			check(not previews.visible,"collapse chapter previews")
	check(app._store.entries.size()==17,"formal campaign contains seventeen levels")
	previews.visible = true
	var prefix:String={"chapter04_first_preview":"第四章第一关","chapter04_second_preview":"第四章第二关","chapter04_third_preview":"第四章第三关"}[preview_id]
	var found:bool=false
	for node:Node in app.find_children("*","Button",true,false):
		if node.text.begins_with(prefix):
			found=true
			node.pressed.emit()
			break
	check(found,"real menu preview button found")
	await process_frame
	await process_frame
	check(app._game!=null and app._game._loaded,"chapter04 first preview loads")
	if app._game==null or not app._game._loaded:
		quit(1)
		return
	var page:Control=app._game
	var report:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(report_path))
	var reference:=Session.new()
	reference.configure(page._session.definition)
	await capture("initial")
	var saw_conflict: bool = false
	for index:int in range(report.commands.size()):
		var command:Dictionary=report.commands[index]
		var before:String=Rules.fingerprint(page._session.state)
		var result:Dictionary=reference.perform(command)
		check(result.accepted and not reference.state.failed,"reference action "+str(index))
		await Harness.command(self,page,command)
		check(Rules.fingerprint(page._session.state)==Rules.fingerprint(reference.state),"GUI matches public state "+str(index))
		if require_conflict_feedback and result.get("events",[]).any(func(e:Dictionary)->bool:return e.get("type")=="element_conflict"):
			saw_conflict = true
			check(page._status.text.contains("相消"),"conflict feedback visible")
		if index==0:
			await Harness.press(self,KEY_Z)
			check(Rules.fingerprint(page._session.state)==before,"first action undo")
			await Harness.command(self,page,command)
		if index==int(report.commands.size()/2):
			var store:=Store.new(app.save_directory.path_join("proof"))
			check(store.load_all().ok,"isolated checkpoint store")
			store.entries=[{"id":reference.definition.id,"definition":reference.definition}]
			check(store.save_session(0,page._session).ok,"save checkpoint")
			var reload:=Store.new(app.save_directory.path_join("proof"))
			check(reload.load_all().ok,"reload checkpoint")
			reload.entries=store.entries.duplicate(true)
			var restored:Dictionary=reload.restore_session()
			check(restored.ok and Rules.fingerprint(restored.session.state)==Rules.fingerprint(reference.state),"checkpoint exact disk replay")
			await capture("checkpoint")
	if require_conflict_feedback: check(saw_conflict,"witness demonstrates thermal conflict")
	check(page._session.state.completed and not page._session.state.failed,"chapter preview completes")
	check(page._session.state.action_count==report.actions and page._session.state.move_count==report.moves and page._session.state.push_count==report.pushes,"reference counters")
	check((await Witness.new().create(reference.definition,page._session.commands)).status=="verified","complete proof verifies")
	check(app._store.profile.completed.is_empty() and not app._store.has_resume(),"preview no campaign changes")
	await capture("complete")
	app._show_menu()
	await process_frame
	check(app._page_name=="menu","return to menu")
	app.queue_free()
	await process_frame
	print("CHAPTER04_FIRST_UI: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
func capture(label:String)->void:
	if not OS.get_cmdline_user_args().has("--capture"):return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/"+capture_prefix+"-"+label+("-min" if OS.get_cmdline_user_args().has("--minimum") else "")+".png"))
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("CH04 UI FAIL: "+label)
