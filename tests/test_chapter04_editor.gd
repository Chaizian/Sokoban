extends SceneTree
const Loader=preload("res://scripts/core/level_loader.gd")
const Doc=preload("res://scripts/editor/editor_document.gd")
const Page=preload("res://scripts/editor/editor_page.gd")
const Codec=preload("res://scripts/core/state_codec.gd")
const Harness=preload("res://tests/ui_harness.gd")
var checks:int=0
var failures:int=0
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	for suffix:String in ["first","second","third"]:
		var loaded:Dictionary=Loader.load_file("res://data/demos/chapter04_"+suffix+"_preview.json")
		check(loaded.ok,"level loads "+suffix)
		var doc:=Doc.new()
		check(doc.load_definition(loaded.definition).ok,"editor import "+suffix)
		var before:Dictionary=doc.export_definition()
		var cell:=Vector3i.ZERO
		for voxel:Dictionary in before.maps[0].voxels:
			if int(voxel.position[2])==-2:
				cell=Vector3i(int(voxel.position[0]),int(voxel.position[1]),-2)
				break
		var painted:Dictionary=doc.place(cell,"air")
		check(painted.ok and painted.get("changed",false),"bottom plane editable "+suffix)
		check(doc.undo() and Codec.canonical(doc.export_definition())==Codec.canonical(before),"bottom edit exact undo "+suffix)
		var other:=Doc.new()
		check(other.load_draft(JSON.parse_string(JSON.stringify(doc.export_definition()))).ok,"draft JSON restores -2")
		check(Codec.canonical(other.definition)==Codec.canonical(before),"draft semantics unchanged")
		check(Loader.validate(other.export_definition()).ok,"playable export remains valid")
		var bad:Dictionary=before.duplicate(true)
		bad.maps[0].bounds.min_h=-3
		check(not doc.load_definition(bad).ok and Codec.canonical(doc.definition)==Codec.canonical(before),"outside editor range rejects atomically")
		var tall:Dictionary=before.duplicate(true)
		tall.maps[0].bounds.height=7
		check(not doc.load_definition(tall).ok,"max six editor planes enforced")
	var page:=Page.new()
	page.save_directory="user://ch04_editor_%d"%Time.get_ticks_usec()
	root.add_child(page)
	await process_frame
	var data:Dictionary=Loader.load_file("res://data/demos/chapter04_first_preview.json").definition
	page._load_level(data)
	await process_frame
	check(page._layer.min_value==-2,"real layer widget reaches -2")
	page._layer.value=-2
	check(page._grid.layer==-2,"layer widget updates canvas")
	var initial:String=Codec.canonical(page.document.definition)
	page._grid.painted.emit(Vector3i(0,0,-2),true)
	check(page.document.undo() and Codec.canonical(page.document.definition)==initial,"real lowest plane paint undo")
	page.queue_free()
	await process_frame
	if OS.get_cmdline_user_args().has("--graphics-roundtrip"): await _roundtrip()
	print("CHAPTER04_EDITOR: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("CH04 EDITOR FAIL: "+label)

func _roundtrip()->void:
	Harness.isolate_window(self)
	create_timer(70).timeout.connect(func()->void:quit(2))
	root.size=Vector2i(960,540)
	var page:=Page.new()
	page.save_directory=ProjectSettings.globalize_path("res://../.dev-logs/ch04_editor_roundtrip_%d"%Time.get_ticks_usec())
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var n:int=0
	for pair:Array in [["first","01"],["second","02"],["third","03"]]:
		var data:Dictionary=Loader.load_file("res://data/demos/chapter04_"+pair[0]+"_preview.json").definition
		page._load_level(data)
		await process_frame
		check(page.document.validate().ok,"loaded in editor "+pair[0])
		var before:String=Codec.canonical(page.document.definition)
		page._save_level()
		n+=1
		check(page._entries.size()==n,"saved list entry "+pair[0])
		page._play_draft()
		await process_frame
		await process_frame
		check(page._game!=null and page._game._loaded,"playtest starts")
		var witness:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/chapter04_revision1/c04_"+pair[1]+"-witness.json"))
		for command:Dictionary in witness.commands:await Harness.command(self,page._game,command)
		check(page._game._session.state.completed and not page._game._session.state.failed,"playtest completes")
		page._return_from_play()
		await process_frame
		await process_frame
		check(Codec.canonical(page.document.definition)==before,"return preserves original draft")
		var path:String=page.save_directory.path_join("roundtrip_"+pair[0]+".json")
		page._export_path(path)
		check(FileAccess.file_exists(path) and Loader.load_file(path).ok,"export valid JSON")
		page._import_path(path)
		await process_frame
		check(Codec.content_hash(page.document.definition)==Codec.content_hash(data),"import preserves semantics")
	check(page._entries.size()==3,"three independent custom entries")
	page.queue_free()
	await process_frame
