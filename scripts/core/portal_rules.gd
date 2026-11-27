extends RefCounted
## 只处理本命令运动实体的最终停点；外层事务负责回滚计数、重力和胜负。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")

static func resolve(definition: Dictionary, state: Dictionary, events: Array[Dictionary]) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var output: Array[Dictionary] = events.duplicate(true)
	if not definition.get("required_features", []).has("portal_tiles"):
		return _result(true, "", next, output)
	var motions: Dictionary = {"boxes": {}, "actors": {}}
	var transported: Dictionary = {"boxes": {}, "actors": {}}
	for event: Dictionary in events:
		var group: String = ""
		match event.get("type", ""):
			"player_moved", "player_climbed": group = "actors"
			"box_moved", "box_pushed", "box_launched": group = "boxes"
			"entity_slid": group = event.get("group", "")
			"entity_teleported":
				if transported.has(event.get("group")): transported[event.group][event.id] = true
				continue
			_: continue
		if motions.has(group): motions[group][event.id] = event.map_id
	var world := World.new(definition, next)
	var processed_groups: Dictionary = {}
	for group: String in ["boxes", "actors"]:
		var ids: Array = motions[group].keys()
		ids.sort()
		for id: String in ids:
			if transported[group].has(id) or not next[group].has(id): continue
			var map_id: String = motions[group][id]
			if group == "boxes":
				var group_id: String = ""
				for leader: String in next.get("glue_groups", {}):
					if next.glue_groups[leader].members.has(id):
						group_id = leader
						break
				if not group_id.is_empty():
					if processed_groups.has(group_id): continue
					processed_groups[group_id] = true
					var transit: Dictionary = _transport_group(definition, next, group_id, map_id, transported.boxes, output)
					if not transit.accepted: return _reject(state, transit.reason)
					continue
			var from: Vector3i = next[group][id]
			var entry: Dictionary = {}
			for feature: Dictionary in definition.get("features", []):
				if feature.get("kind") == "portal" and feature.map_id == map_id and Space.from_array(feature.position) == from:
					entry = feature
					break
			if entry.is_empty(): continue
			var pair: Array[Dictionary] = []
			for feature: Dictionary in definition.features:
				if feature.get("kind") == "portal" and feature.get("pair_id") == entry.pair_id: pair.append(feature)
			if pair.size() != 2: return _reject(state, "invalid_portal_pair")
			var exit: Dictionary = pair[1] if pair[0].id == entry.id else pair[0]
			if exit.map_id != map_id: return _reject(state, "invalid_portal_pair")
			if group == "boxes" and not world.occupant_at(map_id, from + Space.UP_HEIGHT).is_empty():
				return _reject(state, "loaded_box")
			var to: Vector3i = Space.from_array(exit.position)
			if not world.in_bounds(map_id, to) or world.is_solid(map_id, to) or not world.occupant_at(map_id, to).is_empty():
				return _reject(state, "blocked_portal_exit")
			next[group][id] = to
			transported[group][id] = true
			output.append({"type": "entity_teleported", "group": group, "id": id, "map_id": map_id, "from": from, "to": to, "pair_id": entry.pair_id})
	return _result(true, "", next, output)

static func _transport_group(definition: Dictionary, next: Dictionary, group_id: String, map_id: String, transported: Dictionary, output: Array[Dictionary]) -> Dictionary:
	var bonded: Dictionary = next.glue_groups[group_id]
	var members: Array = bonded.members.duplicate()
	members.sort()
	# 先前已传送任一成员即视为整组已处理，禁止出口反弹。
	for id: String in members:
		if transported.has(id): return {"accepted": true}
	var delta := Vector3i.ZERO
	var triggered: bool = false
	var pair_id: String = ""
	for id: String in members:
		for entry: Dictionary in definition.get("features", []):
			if entry.get("kind") != "portal" or entry.map_id != map_id or Space.from_array(entry.position) != next.boxes[id]: continue
			var pair: Array[Dictionary] = []
			for feature: Dictionary in definition.features:
				if feature.get("kind") == "portal" and feature.get("pair_id") == entry.pair_id: pair.append(feature)
			if pair.size() != 2: return {"accepted": false, "reason": "invalid_portal_pair"}
			var exit: Dictionary = pair[1] if pair[0].id == entry.id else pair[0]
			if exit.map_id != map_id: return {"accepted": false, "reason": "invalid_portal_pair"}
			var offset: Vector3i = Space.from_array(exit.position) - next.boxes[id]
			if triggered and offset != delta: return {"accepted": false, "reason": "ambiguous_group_portal"}
			delta = offset
			if not triggered: pair_id = entry.pair_id
			triggered = true
	if not triggered: return {"accepted": true}
	if not str(bonded.get("anchor", "")).is_empty(): return {"accepted": false, "reason": "glued_box"}
	var world := World.new(definition, next)
	# 全员预检后才写入位置；旧占位属于同组时不构成阻挡。
	for id: String in members:
		var from: Vector3i = next.boxes[id]
		var top: String = world.occupant_at(map_id, from + Space.UP_HEIGHT)
		if not top.is_empty() and not members.has(top): return {"accepted": false, "reason": "loaded_box"}
		var to: Vector3i = from + delta
		var occupant: String = world.occupant_at(map_id, to)
		if not world.in_bounds(map_id, to) or world.is_solid(map_id, to) or (not occupant.is_empty() and not members.has(occupant)):
			return {"accepted": false, "reason": "blocked_portal_exit"}
	for id: String in members:
		var from: Vector3i = next.boxes[id]
		next.boxes[id] = from + delta
		transported[id] = true
		output.append({"type": "entity_teleported", "group": "boxes", "id": id, "group_id": group_id, "map_id": map_id, "from": from, "to": from + delta, "pair_id": pair_id})
	return {"accepted": true}

static func _reject(state: Dictionary, reason: String) -> Dictionary:
	return _result(false, reason, state.duplicate(true), [])

static func _result(accepted: bool, reason: String, state: Dictionary, events: Array[Dictionary]) -> Dictionary:
	return {"accepted": accepted, "reason": reason, "state": state, "events": events}
