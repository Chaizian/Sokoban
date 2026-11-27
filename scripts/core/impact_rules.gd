extends RefCounted
## 有效撞击的纯事务工具；不结算重力、资源、计数或胜利。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")
const CAPABILITY: String = "impact_breaking"

static func break_cells(definition: Dictionary, state: Dictionary, map_id: String, cells: Array[Vector3i], source: String = "impact") -> Dictionary:
	var output: Dictionary = {"broken": false, "state": state, "events": []}
	if not definition.get("required_features", []).has(CAPABILITY): return output
	var world := World.new(definition, state)
	var unique: Array[Vector3i] = []
	for cell: Vector3i in cells:
		if not unique.has(cell) and world.in_bounds(map_id, cell) and world.cell_at(map_id, cell) == "breakable":
			unique.append(cell)
	# 固定按 x/y/h 排序，输入排列和重复项不影响事件序列。
	unique.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.x != b.x: return a.x < b.x
		if a.y != b.y: return a.y < b.y
		return a.z < b.z)
	if unique.is_empty(): return output
	var next: Dictionary = state.duplicate(true)
	if not next.has("cell_overrides"): next.cell_overrides = {}
	if not next.cell_overrides.has(map_id): next.cell_overrides[map_id] = {}
	for cell: Vector3i in unique:
		next.cell_overrides[map_id][cell] = "air"
		output.events.append({"type": "voxel_destroyed", "map_id": map_id, "position": cell, "kind": "breakable", "source": source})
	output.broken = true
	output.state = next
	return output

static func flight(definition: Dictionary, state: Dictionary, members: Array, direction: Vector3i, distance: int) -> Dictionary:
	if members.is_empty() or direction not in Space.DIRECTIONS.values() or distance < 1 or distance > 12:
		return _reject(state, "invalid_launch")
	var ids: Array[String] = []
	var map_id: String = ""
	for member: Variant in members:
		if not member is String or not state.get("boxes", {}).has(member) or ids.has(member):
			return _reject(state, "invalid_launch")
		var member_map: String = ""
		for box: Dictionary in definition.boxes:
			if box.id == member: member_map = box.map_id
		if member_map.is_empty() or (not map_id.is_empty() and member_map != map_id):
			return _reject(state, "invalid_launch")
		map_id = member_map
		ids.append(member)
	ids.sort()
	var next: Dictionary = state.duplicate(true)
	var world := World.new(definition, next)
	var starts: Dictionary = {}
	var paths: Dictionary = {}
	for id: String in ids:
		var from: Vector3i = next.boxes[id]
		if not world.in_bounds(map_id, from): return _reject(state, "invalid_launch")
		var top: String = world.occupant_at(map_id, from + Space.UP_HEIGHT)
		if not top.is_empty() and not ids.has(top): return _reject(state, "loaded_box")
		starts[id] = from
		paths[id] = []
	var events: Array = []
	for _step: int in range(distance):
		var impacts: Array[Vector3i] = []
		# 先预检全体，再破坏和平移；任一后续步失败也返回原输入。
		for id: String in ids:
			var target: Vector3i = next.boxes[id] + direction
			var occupant: String = world.occupant_at(map_id, target)
			var kind: String = world.cell_at(map_id, target)
			if not world.in_bounds(map_id, target) or (not occupant.is_empty() and not ids.has(occupant)):
				return _reject(state, "blocked_spring_path")
			if world.is_solid(map_id, target) and (kind != "breakable" or not definition.get("required_features", []).has(CAPABILITY)):
				return _reject(state, "blocked_spring_path")
			for hazard: Dictionary in definition.get("hazards", []):
				if hazard.map_id == map_id and Space.from_array(hazard.position) == target:
					return _reject(state, "blocked_spring_path")
			if kind == "breakable": impacts.append(target)
		var broken: Dictionary = break_cells(definition, next, map_id, impacts)
		next = broken.state
		events.append_array(broken.events)
		world = World.new(definition, next)
		for id: String in ids:
			next.boxes[id] += direction
			paths[id].append(next.boxes[id])
		world = World.new(definition, next)
	for id: String in ids:
		events.append({"type": "box_launched", "id": id, "map_id": map_id, "from": starts[id], "to": next.boxes[id], "path": paths[id]})
	return {"accepted": true, "reason": "", "state": next, "events": events}

static func _reject(state: Dictionary, reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason, "state": state, "events": []}
