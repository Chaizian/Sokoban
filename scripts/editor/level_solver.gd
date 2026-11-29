extends RefCounted
## 公共规则上的有预算广度搜索；状态身份不含计数，避免走路循环制造伪新局面。
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var cancelled: bool = false
var explored: int = 0

func cancel() -> void:
	cancelled = true

func solve(definition: Dictionary, max_states: int = 3000, budget_ms: int = 2000) -> Dictionary:
	cancelled = false
	explored = 0
	if definition.get("required_features") is Array:
		for feature: Variant in definition.required_features:
			if feature not in ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "hazard_jets", "spring_walls", "ice_floors", "portal_tiles", "glue_boxes", "impact_breaking", "water_elements", "fire_elements", "ice_elements", "magnetic_tools", "weighted_boxes", "tagged_goals", "power_resources", "contextual_climbing", "explicit_controls", "automatic_mechanisms"]:
				return {"status": "unsupported", "commands": [], "explored": 0, "reason": "当前求解规则尚未支持该能力，不代表无解。"}
	var checked: Dictionary = Loader.validate(definition)
	if not checked.ok:
		return {"status": "invalid", "commands": [], "explored": 0, "reason": "先修复结构错误。"}
	var start: int = Time.get_ticks_msec()
	var last_yield: int = start
	var nodes: Array[Dictionary] = [{"state": Rules.build_initial_state(checked.definition), "parent": -1, "command": {}}]
	var visited: Dictionary = {_key(nodes[0].state): true}
	var cursor: int = 0
	var commands: Array[Dictionary] = []
	var kinds: Array[String] = ["move"]
	if checked.definition.required_features.has("voxel_height") and not checked.definition.required_features.has("contextual_climbing"): kinds.append("climb")
	if checked.definition.required_features.has("voxel_collapse"): kinds.append("wall_bomb")
	if checked.definition.required_features.has("spring_walls"): kinds.append("spring")
	if checked.definition.required_features.has("glue_boxes"): kinds.append("glue")
	if checked.definition.required_features.has("magnetic_tools"): kinds.append("magnet")
	for kind: String in kinds:
		for direction: String in ["U", "D", "L", "R"]:
			commands.append({"type": kind, "direction": direction})
	if checked.definition.required_features.has("power_resources"): commands.append({"type": "power_push"})
	if checked.definition.required_features.has("explicit_controls") or checked.definition.required_features.has("automatic_mechanisms"):
		commands = commands.filter(func(c: Dictionary) -> bool: return c.type == "move")
		for station: Dictionary in checked.definition.stations: commands.append({"type":"operate", "station_id":station.id})
	# 先让出一帧，取消按钮与状态提示可在搜索开始前呈现。
	await (Engine.get_main_loop() as SceneTree).process_frame
	while cursor < nodes.size():
		if cancelled: return _result("unknown", [], "已取消，不能据此判无解。")
		if Time.get_ticks_msec() - start >= budget_ms: return _result("unknown", [], "达到时间预算。")
		var node: Dictionary = nodes[cursor]
		for command: Dictionary in commands:
			var result: Dictionary = Rules.apply_command(checked.definition, node.state, command)
			if not result.accepted or result.state.failed: continue
			if result.state.completed:
				var witness: Array[Dictionary] = [command.duplicate(true)]
				var index: int = cursor
				while int(nodes[index].parent) >= 0:
					witness.push_front(nodes[index].command.duplicate(true))
					index = int(nodes[index].parent)
				return _result("solved", witness, "已找到解；未评价最少推动。")
			var key: String = _key(result.state)
			if visited.has(key): continue
			if nodes.size() >= max_states: return _result("unknown", [], "达到搜索局面预算。")
			visited[key] = true
			nodes.append({"state": result.state, "parent": cursor, "command": command})
		cursor += 1
		explored = cursor
		if Time.get_ticks_msec() - last_yield >= 12:
			await (Engine.get_main_loop() as SceneTree).process_frame
			last_yield = Time.get_ticks_msec()
	return _result("unsolvable", [], "当前完整规则状态空间已穷尽，未找到解。")

func _result(status: String, commands: Array, reason: String) -> Dictionary:
	return {"status": status, "commands": commands, "explored": explored, "reason": reason}

static func _key(state: Dictionary) -> String:
	var identity: Dictionary = state.duplicate(true)
	for counter: String in ["action_count", "move_count", "push_count", "pull_count", "item_use_count"]:
		identity.erase(counter)
	return Rules.fingerprint(identity)
