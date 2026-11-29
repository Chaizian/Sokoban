extends "res://tests/test_chapter02.gd"
const Controls = preload("res://scripts/ui/context_controls.gd")
const Space = preload("res://scripts/core/cell_space.gd")

func _initialize() -> void:
	var witnesses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter02/witnesses.json"))
	for id: String in witnesses:
		var loaded: Dictionary = Loader.load_file("res://data/levels/" + id + ".json")
		check(loaded.ok, id + " new definition loads")
		if not loaded.ok: continue
		var d: Dictionary = loaded.definition
		check(d.revision == 3, id + " revision2")
		check(d.required_features.has("voxel_height") and d.required_features.slice(-2) == ["contextual_climbing", "automatic_mechanisms"], id + " three capability contract")
		check(d.ladders.is_empty(), id + " no wall ladders required")
		check(d.stations.size() == (1 if id == "c02_02" else 0), id + " station count")
		var positions: Array = []
		for station: Dictionary in d.stations:
			var key: String = str(station.map_id) + str(station.position)
			check(not positions.has(key), id + " unique station position")
			positions.append(key)
			check(station.id == "detonator" and station.action == "wall_bomb" and Space.from_array(station.position) == Vector3i(4,4,0) and Space.from_array(station.target_position) == Vector3i(5,4,0), "fixed detonator")
		var s := Session.new()
		s.configure(d)
		var operate_count: int = 0
		for i: int in range(witnesses[id].commands.size()):
			var command: Dictionary = witnesses[id].commands[i]
			check(command.type in ["move", "operate"], id + " public commands only")
			var before: String = Rules.fingerprint(s.state)
			check(not s.perform({"type":"climb", "direction":"L"}).accepted and Rules.fingerprint(s.state) == before, id + " old explicit climb rejected atomically")
			for interaction: Dictionary in Controls.interactions(d,s.state):
				check(interaction.get("command", {}).get("type", "") != "climb" and interaction.get("type", "") != "climb", id + " E offers no climb")
			if command.type == "operate":
				operate_count += 1
				check(not s.perform({"type":"wall_bomb", "direction":"R"}).accepted and Rules.fingerprint(s.state) == before, "direct bomb bypass rejected")
			var result: Dictionary = s.perform(command)
			check(result.accepted and not s.state.failed, id + " new route step " + str(i+1))
			if not result.accepted: break
			if command.type == "operate":
				check(Rules.fingerprint(s.state) != before and s.state.cell_overrides.main[Vector3i(5,3,0)] == "air" and s.state.cell_overrides.main[Vector3i(5,4,0)] == "air", "operate really destroys both supports")
				check(s.state.rocks.rock_1 == Vector3i(5,3,0), "northern rock remains roadblock")
			if id == "c02_02" and i == 31:
				check(s.state.actors.actor_1 == Vector3i(3,2,1) and s.state.boxes.box_2 == Vector3i(4,3,0), "reroute uses original terrace without moving freight")
			if id == "c02_02" and i == 32:
				check(s.state.actors.actor_1 == Vector3i(4,2,0), "north pushing side reachable")
		check(operate_count == (1 if id == "c02_02" else 0), id + " exact operate count")
		print("C02 NEW HASH ", id, " ", Rules.fingerprint(s.state))
	# 复用既有公开Session边界的全部计数、逐步撤销、重放及危险语义断言。
	super._initialize()
