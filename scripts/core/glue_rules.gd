extends RefCounted
## 胶组仅记录连接；位置仍由 boxes 唯一持有，事务结算交给 HeightRules。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")

static func _group(state: Dictionary, box_id: String) -> String:
	for id: String in state.get("glue_groups", {}):
		if state.glue_groups[id].members.has(box_id): return id
	return ""

static func members(state: Dictionary, box_id: String) -> Array[String]:
	var output: Array[String] = []
	var group_id: String = _group(state, box_id)
	if group_id.is_empty(): output.append(box_id)
	else: output.assign(state.glue_groups[group_id].members)
	output.sort()
	return output

static func prepare(definition: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	if not definition.get("required_features", []).has("glue_boxes") or command.size() != 2 or command.get("type") != "glue" or not Space.DIRECTIONS.has(command.get("direction")):
		return _reject(state, "unsupported_command")
	var map_id: String = state.active_map_id
	var at: Vector3i = state.actors[state.active_actor_id] + Space.DIRECTIONS[command.direction]
	var world := World.new(definition, state)
	if world.cell_at(map_id, at) not in ["wall", "stone"]: return _reject(state, "invalid_glue_anchor")
	var glue: Dictionary = {}
	for feature: Dictionary in definition.get("features", []):
		if feature.get("kind") == "glue" and feature.get("map_id") == map_id and Space.from_array(feature.position) == at:
			glue = feature
			break
	if glue.is_empty(): return _reject(state, "no_glue")
	if not Space.DIRECTIONS.has(glue.get("direction")) or glue.get("mode") not in ["bond", "anchor"]: return _reject(state, "invalid_glue")
	var front: String = world.box_at(map_id, at + Space.DIRECTIONS[glue.direction])
	if front.is_empty(): return _reject(state, "no_glue_cargo")
	var group_id: String = _group(state, front)
	var ids: Array[String] = members(state, front)
	var released: bool = not group_id.is_empty()
	if not released and glue.mode == "bond":
		var cursor: int = 0
		while cursor < ids.size():
			var position: Vector3i = state.boxes[ids[cursor]]
			cursor += 1
			for offset: Vector3i in Space.DIRECTIONS.values():
				var adjacent: String = world.box_at(map_id, position + offset)
				if adjacent.is_empty() or ids.has(adjacent): continue
				if not _group(state, adjacent).is_empty(): return _reject(state, "touches_existing_group")
				ids.append(adjacent)
		if ids.size() < 2: return _reject(state, "not_enough_boxes")
	ids.sort()
	var next: Dictionary = state.duplicate(true)
	if released: next.glue_groups.erase(group_id)
	else:
		group_id = ids[0]
		if not next.has("glue_groups"): next.glue_groups = {}
		next.glue_groups[group_id] = {"members": ids.duplicate(), "anchor": str(glue.id) if glue.mode == "anchor" else ""}
	if not released and int(glue.get("turns", 0)) > 0: next.glue_groups[group_id]["turns_left"] = int(glue.turns)
	return {"accepted": true, "reason": "", "state": next, "events": [{"type": "box_released" if released else "box_bonded", "id": front, "group_id": group_id, "members": ids.duplicate(), "map_id": map_id}]}

static func _map(definition: Dictionary, box_id: String) -> String:
	for box: Dictionary in definition.boxes:
		if box.id == box_id: return box.map_id
	return ""

static func _nozzle(definition: Dictionary, map_id: String, position: Vector3i) -> bool:
	for hazard: Dictionary in definition.get("hazards", []):
		if hazard.map_id == map_id and Space.from_array(hazard.position) == position: return true
	return false

static func prepare_launch(definition: Dictionary, state: Dictionary, box_id: String, direction: Vector3i, distance: int, capacity: int) -> Dictionary:
	if not state.boxes.has(box_id) or direction not in Space.DIRECTIONS.values() or distance < 1 or distance > 12 or capacity < 1 or capacity > 12:
		return _reject(state, "invalid_launch")
	var ids: Array[String] = members(state, box_id)
	var group_id: String = _group(state, box_id)
	if not group_id.is_empty() and not str(state.glue_groups[group_id].anchor).is_empty(): return _reject(state, "glued_box")
	var weight: int = 0
	for box: Dictionary in definition.boxes:
		if ids.has(box.id): weight += int(box.get("weight", 1))
	if weight > capacity: return _reject(state, "spring_over_capacity")
	var map_id: String = _map(definition, box_id)
	var world := World.new(definition, state)
	if definition.required_features.has("impact_breaking"):
		return load("res://scripts/core/impact_rules.gd").flight(definition, state, ids, direction, distance)
	var events: Array[Dictionary] = []
	for id: String in ids:
		var from: Vector3i = state.boxes[id]
		var top: String = world.occupant_at(map_id, from + Space.UP_HEIGHT)
		if not top.is_empty() and not ids.has(top): return _reject(state, "loaded_box")
		var path: Array[Vector3i] = []
		for step: int in range(1, distance + 1):
			var cell: Vector3i = from + direction * step
			var occupant: String = world.occupant_at(map_id, cell)
			if not world.in_bounds(map_id, cell) or world.is_solid(map_id, cell) or _nozzle(definition, map_id, cell) or (not occupant.is_empty() and not ids.has(occupant)):
				return _reject(state, "blocked_spring_path")
			path.append(cell)
		var to: Vector3i = path.back()
		events.append({"type": "box_launched", "id": id, "map_id": map_id, "from": from, "to": to, "path": path})
	var next: Dictionary = state.duplicate(true)
	for event: Dictionary in events: next.boxes[event.id] = event.to
	return {"accepted": true, "reason": "", "state": next, "events": events}

static func fall_group(definition: Dictionary, state: Dictionary, group_id: String) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var output: Dictionary = {"state": next, "events": [], "failed": false, "reason": "", "id": ""}
	if not next.get("glue_groups", {}).has(group_id): return output
	if not str(next.glue_groups[group_id].anchor).is_empty(): return output
	var ids: Array[String] = []
	ids.assign(next.glue_groups[group_id].members)
	ids.sort()
	if ids.is_empty(): return output
	var map_id: String = _map(definition, ids[0])
	var starts: Dictionary = {}
	for id: String in ids: starts[id] = next.boxes[id]
	var world := World.new(definition, next)
	while true:
		var supported: bool = false
		for id: String in ids:
			if world.has_support(map_id, next.boxes[id]): supported = true
		if supported:
			var struck: Array[Vector3i] = []
			if definition.required_features.has("impact_breaking") and next.boxes[ids[0]].z < starts[ids[0]].z:
				for id: String in ids:
					var below: Vector3i = next.boxes[id] - Space.UP_HEIGHT
					if world.cell_at(map_id, below) == "breakable": struck.append(below)
			if struck.is_empty(): break
			var broken: Dictionary = load("res://scripts/core/impact_rules.gd").break_cells(definition, next, map_id, struck, "impact_fall")
			next.cell_overrides = broken.state.cell_overrides.duplicate(true)
			output.events.append_array(broken.events)
			world = World.new(definition, next)
			continue
		# 整步预检，失败时保留最后一层合法位置。
		for id: String in ids:
			var below: Vector3i = next.boxes[id] - Space.UP_HEIGHT
			var occupant: String = world.occupant_at(map_id, below)
			var reason: String = ""
			if not world.in_bounds(map_id, below): reason = "fell_out"
			elif world.is_solid(map_id, below) or _nozzle(definition, map_id, below): reason = "blocked_fall"
			elif not occupant.is_empty() and not ids.has(occupant): reason = "crushed"
			if not reason.is_empty():
				output.failed = true
				output.reason = reason
				output.id = id
				break
		if output.failed: break
		for id: String in ids: next.boxes[id] -= Space.UP_HEIGHT
	for id: String in ids:
		if starts[id] != next.boxes[id]: output.events.append({"type": "entity_fell", "id": id, "map_id": map_id, "from": starts[id], "to": next.boxes[id]})
	return output

static func _reject(state: Dictionary, reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason, "state": state, "events": []}
