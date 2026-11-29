extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Game = preload("res://scripts/ui/game_page.gd")

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var d: Dictionary = Loader.load_file("res://data/demos/power_resources_demo.json").definition.duplicate(true)
	d.required_features = ["voxel_grid", "voxel_height", "voxel_collapse", "glue_boxes", "power_resources"]
	d.maps[0].bounds = {"width":6,"depth":5,"min_h":-1,"height":6}
	var voxels: Array = []
	for y: int in range(5):
		for x: int in range(6):
			voxels.append({"position":[x,y,-1],"kind":"stone"})
			if x in [0,5] or y in [0,4]: voxels.append({"position":[x,y,0],"kind":"wall"})
	voxels.append_array([{"position":[1,1,0],"kind":"stone"},{"position":[2,1,0],"kind":"stone"},{"position":[2,1,1],"kind":"wall"},{"position":[2,2,0],"kind":"breakable"}])
	d.maps[0].voxels = voxels
	d.actors[0].position = [1,1,1]
	d.boxes[0].position = [2,2,1]
	d.boxes[0].weight = 1
	d.goals[0].position = [4,3,0]
	d.pickups = []
	d.features = [{"id":"anchor","map_id":"main","position":[2,1,1],"kind":"glue","direction":"D","mode":"anchor","turns":4}]
	d.initial_inventory[d.active_actor_id] = {"wall_bomb":1,"power_charge":1}
	var loaded: Dictionary = Loader.validate(d)
	if not loaded.ok: printerr("FAIL fixture: ",loaded.errors); quit(1); return
	var session := Session.new()
	session.configure(loaded.definition)
	for command: Dictionary in [{"type":"glue","direction":"R"},{"type":"move","direction":"D"},{"type":"wall_bomb","direction":"R"},{"type":"move","direction":"R"}]:
		var action: Dictionary = session.perform(command)
		if not action.accepted or session.state.failed: printerr("FAIL setup: ",command,action.reason); quit(1); return
	var before: String = Rules.fingerprint(session.state)
	var trial: Dictionary = Rules.apply_command(d,session.state,{"type":"power_push"})
	if not trial.accepted or not trial.state.failed: printerr("FAIL setup must trigger real expiry and crushing"); quit(1); return
	var page := Game.new()
	page.level_definition = d
	page.initial_session = session
	root.add_child(page)
	await process_frame
	page._preview_action({"type":"power_push"})
	var passed: bool = page._modal_body.text.contains("警告：执行后会失败") and Rules.fingerprint(session.state) == before
	page._close_modal()
	passed = passed and Rules.fingerprint(session.state) == before
	page.queue_free()
	await process_frame
	print("POWER_PREVIEW: danger_and_cancel=",passed)
	quit(0 if passed else 1)
