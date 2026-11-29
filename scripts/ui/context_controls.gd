extends RefCounted
## 操作意图映射不改变规则状态；方向键优先推箱，只有台地自动攀上。
const World = preload("res://scripts/core/voxel_world.gd")
const Space = preload("res://scripts/core/cell_space.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")

static func movement(definition: Dictionary, state: Dictionary, direction: String) -> Dictionary:
	var command: Dictionary = {"type": "move", "direction": direction}
	if definition.required_features.has("contextual_climbing") or not definition.required_features.has("voxel_height"): return command
	var world := World.new(definition, state)
	var target: Vector3i = state.actors[state.active_actor_id] + Space.DIRECTIONS[direction]
	if world.cell_at(state.active_map_id, target) in ["stone", "breakable"]:
		var climb: Dictionary = {"type": "climb", "direction": direction}
		if Rules.apply_command(definition, state, climb).accepted: return climb
	return command

static func interactions(definition: Dictionary, state: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if definition.required_features.has("explicit_controls") or definition.required_features.has("automatic_mechanisms"):
		for station: Dictionary in definition.stations:
			if station.map_id == state.active_map_id and Space.from_array(station.position) == state.actors[state.active_actor_id]:
				result.append({"command":{"type":"operate","station_id":station.id}, "target":load("res://scripts/core/station_rules.gd").target(definition,station),"label":{"spring":"弹射","glue":"粘附 / 释放","magnet":"磁力运输","wall_bomb":"引爆支撑","power_push":"强化搬运"}[station.action]})
		return result
	if not definition.required_features.has("voxel_height"):
		if Rules.apply_command(definition, state, {"type":"power_push"}).accepted: result.append({"command":{"type":"power_push"}, "target":state.actors[state.active_actor_id], "label":"自身：强化搬运"})
		return result
	var world := World.new(definition, state)
	for direction: String in ["U", "D", "L", "R"]:
		var target: Vector3i = state.actors[state.active_actor_id] + Space.DIRECTIONS[direction]
		var type: String = "wall_bomb" if world.cell_at(state.active_map_id, target) == "breakable" else "climb"
		for feature: Dictionary in definition.features:
			if feature.get("kind") in ["spring", "glue", "magnet"] and feature.map_id == state.active_map_id and Space.from_array(feature.position) == target:
				type = feature.kind
		var command: Dictionary = {"type": type, "direction": direction}
		if type == "climb" and definition.required_features.has("contextual_climbing"): continue
		var trial: Dictionary = Rules.apply_command(definition, state, command)
		if trial.accepted:
			var label: String = "破坏支撑" if type == "wall_bomb" else ("爬上箱子" if not world.box_at(state.active_map_id, target).is_empty() else ("爬上落石" if not world.rock_at(state.active_map_id, target).is_empty() else "攀上台地"))
			if type == "magnet": label = "预览磁力运输"
			if type == "spring": label = "预览弹簧运输"
			if type == "glue": label = "预览解除粘胶" if trial.events.any(func(e: Dictionary) -> bool: return e.type == "box_released") else "预览粘附 / 组合"
			result.append({"command": command, "target": target, "label": label})
	if definition.required_features.has("power_resources") and Rules.apply_command(definition, state, {"type":"power_push"}).accepted:
		result.append({"command":{"type":"power_push"}, "target":state.actors[state.active_actor_id], "label":"自身：强化搬运"})
	return result

static func preferred(candidates: Array[Dictionary], facing: String) -> Dictionary:
	for candidate: Dictionary in candidates:
		if candidate.command.get("direction", "") == facing: return candidate
	return candidates[0] if candidates.size() == 1 else {}

static func blocked_hint(definition: Dictionary, state: Dictionary) -> String:
	if definition.required_features.has("explicit_controls"): return "站到操作位按 E；方向键移动，Enter确认预览。"
	var messages: Dictionary = {"blocked_magnet_ray": "磁力射线被挡住。", "no_magnet_cargo": "箭头前三格内没有金属箱。", "magnet_too_close": "已靠近磁体。", "blocked_magnet_destination": "金属箱落点被挡住或越界。", "not_enough_boxes": "组合胶台需要至少两只同高相邻的箱子。", "no_glue_cargo": "先把箱子放到胶台箭头前一格。", "touches_existing_group": "相邻箱已有连接，先解除原组合。", "no_spring_cargo": "先把箱子放到弹簧箭头前一格。", "spring_over_capacity": "弹簧承载不足，先解胶或换用足够承载的弹簧。", "blocked_spring_path": "弹射路径被挡住，先清出整段路线。", "glued_box": "货物仍粘在墙上，先解胶才能运输。", "loaded_box": "箱上还有物体，请先移开。", "ambiguous_group_portal": "组合同时触发了不同的传送方向，请调整入口站位。"}
	for direction: String in ["U", "D", "L", "R"]:
		var target: Vector3i = state.actors[state.active_actor_id] + Space.DIRECTIONS[direction]
		for feature: Dictionary in definition.features:
			if feature.kind not in ["spring", "glue", "magnet"] or feature.map_id != state.active_map_id or Space.from_array(feature.position) != target: continue
			var result: Dictionary = Rules.apply_command(definition, state, {"type": feature.kind, "direction": direction})
			if not result.accepted and messages.has(result.reason): return messages[result.reason]
	return ""
