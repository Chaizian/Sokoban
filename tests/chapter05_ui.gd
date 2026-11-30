extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Editor = preload("res://scripts/editor/editor_page.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("C05 UI FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(180).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540) if OS.get_cmdline_user_args().has("--minimum") else Vector2i(1280,720)
	var app: Control = App.instantiate()
	app.save_directory="user://c05_ui_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	check(app._ready_ok and app._store.entries.size()==17,"five chapters loaded")
	# 用真实公共解法完成前置章节，正常解锁；不写虚假成绩或启用自由选关。
	for index: int in range(11):
		var seed := Session.new()
		seed.configure(app._store.entries[index].definition)
		for command: Dictionary in commands_for(index): check(seed.perform(command).accepted,"real prerequisite witness")
		check(app._store.record_complete(index,seed).ok,"legitimate prerequisite completion")
	check(app._store.is_unlocked(11) and not app._store.is_unlocked(12),"fifth initially locked")
	app._open_level(11)
	await process_frame
	for command: Dictionary in commands_for(11): await Harness.command(self,app._game,command)
	check(app._game._session.state.completed,"fourth finale completes")
	await click(app,"完成本章")
	var next_found: bool = false
	for button: Node in app.find_children("*","Button",true,false):
		if button.text=="进入下一章": next_found=true; button.pressed.emit(); break
	await process_frame
	check(next_found and app._game._session.definition.id=="c05_01","fourth ending routes to fifth")
	for n: int in range(1,6):
		await process_frame
		await process_frame
		var page: Control = app._game
		var id: String = page._session.definition.id
		check(not page._rule_card.visible and not page._lesson_details.text.is_empty(),"rules "+id)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/"+id+"-start-"+str(root.size.x)+".png"))
		var reference := Session.new()
		reference.configure(page._session.definition)
		var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter05/"+id+"-witness.json"))
		for command: Dictionary in report.commands:
			check(reference.perform(command).accepted,"reference accepted "+id)
			await Harness.command(self,page,command)
			check(Rules.fingerprint(page._session.state)==Rules.fingerprint(reference.state),"keyboard parity "+id+str(reference.commands.size()))
		check(page._session.state.completed and app._store.is_completed(n+11),"complete and persist "+id)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/"+id+"-end-"+str(root.size.x)+".png"))
		# 与编辑试玩相同的Document/导出入口，避免只验Loader而漏掉组合协议。
		var editor := Editor.new()
		editor.save_directory="user://c05_editor_"+str(OS.get_process_id())
		root.add_child(editor)
		await process_frame
		editor._load_level(page._session.definition)
		await process_frame
		check(editor.document.export_definition().id==id,"graphical editor opens "+id)
		if n==5:
			var before: String = Codec.canonical(editor.document.export_definition())
			editor._save_level()
			check(editor._entries.size()==1,"editor saves custom level")
			var path: String = editor.save_directory.path_join("fifth-roundtrip.json")
			editor._export_path(path)
			editor._import_path(path)
			check(Codec.canonical(editor.document.export_definition())==before,"file export/import exact")
			var tool: int = editor._tool.selected
			var layer: float = editor._layer.value
			editor._play_draft()
			await process_frame
			await process_frame
			check(is_instance_valid(editor._game),"editor play starts")
			for action: Dictionary in report.commands: await Harness.command(self,editor._game,action)
			check(editor._game._session.state.completed,"imported level witness completes in playtest")
			editor._return_from_play()
			await process_frame
			await process_frame
			check(Codec.canonical(editor.document.export_definition())==before and editor._tool.selected==tool and editor._layer.value==layer,"play return preserves draft tool and layer")
		editor.queue_free()
		await process_frame
		await click(app,"下一关" if n<5 else "完成本章")
	await process_frame
	var next_count: int = 0
	for button: Node in app.find_children("*","Button",true,false):
		if button.text=="进入下一章": next_count+=1
	var reloaded := Store.new(app.save_directory)
	check(reloaded.load_all().ok and reloaded.profile.completed.size()==17 and reloaded.first_unfinished()==-1 and not reloaded.has_resume(),"all seventeen completions survive fresh service")
	check(next_count==0,"final chapter has no sixth chapter button")
	app.queue_free()
	await process_frame
	print("CHAPTER05_UI checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func click(app: Control, text: String) -> void:
	for button: Node in app.find_children("*","Button",true,false):
		if button.text==text and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			await process_frame
			await process_frame
			return
	check(false,"button missing "+text)

func commands_for(index: int) -> Array:
	var id: String = "c%02d_%02d" % [index/3+1,index%3+1]
	if index<3:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
		var commands: Array = []
		for direction: String in str(data[id].solution).to_upper(): commands.append({"type":"move","direction":direction})
		return commands
	if index<9:
		return JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter%02d/witnesses.json" % [index/3+1]))[id].commands
	return JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter04/"+id+"-witness.json")).commands
