extends RefCounted
## 只延续本次动作的平面惯性；落地、计数及胜负由外层事务结算。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")

static func resolve(definition: Dictionary, state: Dictionary, events: Array[Dictionary]) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var output: Array[Dictionary] = events.duplicate(true)
	if not definition.get("required_features", []).has("ice_floors") and not definition.required_features.has("ice_elements"):
		return {"state": next, "events": output}
	var motions: Dictionary = {"boxes": {}, "actors": {}}
	for event: Dictionary in events:
		var group: String = ""
		match event.get("type", ""):
			"player_moved", "player_climbed": group = "actors"
			"box_pushed", "box_launched", "box_moved": group = "boxes"
			_: continue
		var delta: Vector3i = event.to - event.from
		var direction := Vector3i(signi(delta.x), signi(delta.y), 0)
		if absi(direction.x) + absi(direction.y) != 1:
			continue
		motions[group][event.id] = {"map_id": event.map_id, "direction": direction}
	# 箱子先腾出路径，让同次推动的玩家能跟随；同组按ID稳定排序。
	var world := World.new(definition, next)
	var processed_boxes: Dictionary = {}
	for group: String in ["boxes", "actors"]:
		var ids: Array = motions[group].keys()
		ids.sort()
		for id: String in ids:
			if group == "boxes" and processed_boxes.has(id): continue
			if not next[group].has(id):
				continue
			var motion: Dictionary = motions[group][id]
			if group == "boxes":
				var bonded: Dictionary = {}
				for candidate: Dictionary in next.get("glue_groups", {}).values():
					if candidate.members.has(id): bonded = candidate; break
				if not bonded.is_empty():
					for member: String in bonded.members: processed_boxes[member] = true
					if str(bonded.anchor).is_empty(): _slide_group(definition, next, output, bonded.members, motions.boxes, motion.map_id, motion.direction)
					continue
			var map_id: String = motion.map_id
			var from: Vector3i = next[group][id]
			if group == "boxes" and not world.occupant_at(map_id, from + Space.UP_HEIGHT).is_empty():
				continue
			var position: Vector3i = from
			var path: Array[Vector3i] = []
			# 冰面覆盖不提供支撑；其地板被破坏时应立即落下，不能凭覆盖跨洞。
			while _is_ice(definition, map_id, position, world) and world.has_support(map_id, position):
				var destination: Vector3i = position + motion.direction
				if not world.in_bounds(map_id, destination) or world.is_solid(map_id, destination) or not world.occupant_at(map_id, destination).is_empty():
					break
				position = destination
				next[group][id] = position
				path.append(position)
				# 缺口可进入但不能越过，下一阶段统一重力结算。
				if not world.has_support(map_id, position):
					break
			if not path.is_empty():
				output.append({"type": "entity_slid", "id": id, "map_id": map_id, "group": group, "from": from, "to": position, "path": path})
	return {"state": next, "events": output}

static func _slide_group(definition: Dictionary, next: Dictionary, output: Array[Dictionary], members: Array, motions: Dictionary, map_id: String, direction: Vector3i) -> void:
	var starts: Dictionary = {}
	var paths: Dictionary = {}
	for id: String in members:
		if not motions.has(id) or motions[id].direction != direction: return
		starts[id] = next.boxes[id]
		paths[id] = []
	var world := World.new(definition, next)
	while true:
		# 混合接触面会刹停：不让冰上的成员拖着普通地面成员单独前进。
		for id: String in members:
			var position: Vector3i = next.boxes[id]
			if not _is_ice(definition, map_id, position, world) or not world.has_support(map_id, position):
				_append_group_slides(next, output, members, starts, paths, map_id)
				return
			var above: String = world.occupant_at(map_id, position + Space.UP_HEIGHT)
			if not above.is_empty() and not members.has(above):
				_append_group_slides(next, output, members, starts, paths, map_id)
				return
		for id: String in members:
			var destination: Vector3i = next.boxes[id] + direction
			var occupied: String = world.occupant_at(map_id, destination)
			if not world.in_bounds(map_id, destination) or world.is_solid(map_id, destination) or (not occupied.is_empty() and not members.has(occupied)):
				_append_group_slides(next, output, members, starts, paths, map_id)
				return
		for id: String in members:
			next.boxes[id] += direction
			paths[id].append(next.boxes[id])

static func _append_group_slides(next: Dictionary, output: Array[Dictionary], members: Array, starts: Dictionary, paths: Dictionary, map_id: String) -> void:
	for id: String in members:
		if not paths[id].is_empty(): output.append({"type": "entity_slid", "id": id, "group": "boxes", "map_id": map_id, "from": starts[id], "to": next.boxes[id], "path": paths[id]})

static func _is_ice(definition: Dictionary, map_id: String, position: Vector3i, world: RefCounted) -> bool:
	if definition.required_features.has("ice_elements") and world.cell_at(map_id, position - Space.UP_HEIGHT) == "glacier": return true
	for feature: Dictionary in definition.get("features", []):
		if feature.get("kind") == "ice" and feature.get("map_id") == map_id and Space.from_array(feature.position) == position:
			return true
	return false
