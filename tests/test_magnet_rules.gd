extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func check(ok: bool, label: String) -> void:
	if not ok: failures += 1; print("FAIL: " + label)
func _initialize() -> void:
	var loaded: Dictionary = Loader.load_file("res://data/demos/magnet_demo.json")
	check(loaded.ok, "demo loads")
	if not loaded.ok: print(loaded.errors); quit(1); return
	var data: Dictionary = loaded.definition
	var state: Dictionary = Rules.build_initial_state(data)
	var before: String = Rules.fingerprint(state)
	var result: Dictionary = Rules.apply_command(data, state, {"type":"magnet", "direction":"U"})
	check(result.accepted and result.state.boxes.metal == Vector3i(4,2,0), "attract")
	check(Rules.fingerprint(state) == before, "input immutable")
	check(result.state.action_count == 1 and result.state.push_count == 0 and result.state.move_count == 0 and result.key_action, "action counters")
	var session = load("res://scripts/game/game_session.gd").new()
	session.configure(data)
	session.perform({"type":"magnet", "direction":"U"})
	check(session.undo() and Rules.fingerprint(session.state) == before, "undo exact")
	for kind: String in ["wood", "range", "loaded", "close", "wall"]:
		var variant: Dictionary = data.duplicate(true)
		match kind:
			"wood": variant.boxes[0].material = "wood"
			"range":
				variant.boxes[0].position = [6,2,0]
				variant.maps[0].voxels = variant.maps[0].voxels.filter(func(v:Dictionary)->bool:return not (int(v.position[0])==6 and int(v.position[1])==2 and int(v.position[2])==0))
			"loaded":
				var load_box:Dictionary=variant.boxes[0].duplicate(true)
				load_box.id="load"
				load_box.position=[5,2,1]
				variant.boxes.append(load_box)
				variant.goals.append({"id":"load_goal","map_id":"main","position":[4,4,0],"accept_tag":"neutral"})
			"close": variant.boxes[0].position = [3,2,0]
			"wall": variant.maps[0].voxels.append({"position":[3,2,0],"kind":"wall"})
		var input: Dictionary = Rules.build_initial_state(variant)
		var snapshot: String = Rules.fingerprint(input)
		var denied: Dictionary = Rules.apply_command(variant,input,{"type":"magnet","direction":"U"})
		check(not denied.accepted and Rules.fingerprint(denied.state)==snapshot,"rollback " + kind)
	var icy:Dictionary=data.duplicate(true)
	icy.required_features=["voxel_grid","voxel_height","ice_floors","magnetic_tools"]
	icy.features.append({"id":"ice_contact","kind":"ice","map_id":"main","position":[4,2,0]})
	check(Loader.validate(icy).ok,"magnet ice combination valid")
	var slid:Dictionary=Rules.apply_command(icy,Rules.build_initial_state(icy),{"type":"magnet","direction":"U"})
	check(slid.accepted and slid.state.boxes.metal==Vector3i(3,2,0),"magnet motion continues over ice in same transaction")
	var current: Dictionary = result.state
	for direction: String in "RUU": current = Rules.apply_command(data,current,{"type":"move","direction":direction}).state
	var repel: Dictionary = Rules.apply_command(data,current,{"type":"magnet","direction":"R"})
	check(repel.accepted and repel.state.completed and repel.state.boxes.metal==Vector3i(4,3,0),"repel victory")
	print("MAGNET_RULES failures: ",failures)
	quit(1 if failures else 0)
