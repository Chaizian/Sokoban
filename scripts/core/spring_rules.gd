extends RefCounted
## 只预检整段弹射并搬运箱子；计数、胜利及落地由公共高度事务负责。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")

static func prepare(definition: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	if not definition.get("required_features", []).has("spring_walls") or command.size() != 2 or command.get("type") != "spring" or not Space.DIRECTIONS.has(command.get("direction")):
		return _reject(state, "unsupported_command")
	var map_id: String = state.active_map_id
	var actor: Vector3i = state.actors[state.active_actor_id]
	var anchor: Vector3i = actor + Space.DIRECTIONS[command.direction]
	var world := World.new(definition, state)
	if not world.in_bounds(map_id, anchor) or world.cell_at(map_id, anchor) not in ["wall", "stone"]:
		return _reject(state, "invalid_spring_anchor")
	var spring: Dictionary = {}
	for feature: Dictionary in definition.get("features", []):
		if feature.get("kind") == "spring" and feature.get("map_id") == map_id and Space.from_array(feature.position) == anchor:
			spring = feature
			break
	if spring.is_empty():
		return _reject(state, "no_spring")
	return launch(definition, state, spring)

static func launch(definition: Dictionary, state: Dictionary, spring: Dictionary) -> Dictionary:
	var map_id: String = spring.map_id
	var anchor: Vector3i = Space.from_array(spring.position)
	var world := World.new(definition, state)
	if not Space.DIRECTIONS.has(spring.get("direction")) or not _bounded(spring.get("range")) or not _bounded(spring.get("capacity")):
		return _reject(state, "invalid_spring")
	var direction: Vector3i = Space.DIRECTIONS[spring.direction]
	var from: Vector3i = anchor + direction
	var box_id: String = world.box_at(map_id, from)
	if box_id.is_empty():
		return _reject(state, "no_spring_cargo")
	for bonded: Dictionary in state.get("glue_groups", {}).values():
		if bonded.members.has(box_id):
			return load("res://scripts/core/glue_rules.gd").prepare_launch(definition, state, box_id, direction, int(spring.range), int(spring.capacity))
	var weight: int = 1
	for box: Dictionary in definition.boxes:
		if box.id == box_id:
			weight = int(box.get("weight", 1))
			break
	if weight > int(spring.capacity):
		return _reject(state, "spring_over_capacity")
	if not world.occupant_at(map_id, from + Space.UP_HEIGHT).is_empty():
		return _reject(state, "loaded_box")
	if definition.required_features.has("impact_breaking"):
		return load("res://scripts/core/impact_rules.gd").flight(definition, state, [box_id], direction, int(spring.range))
	var path: Array[Vector3i] = []
	for step: int in range(1, int(spring.range) + 1):
		var cell: Vector3i = from + direction * step
		var occupant: String = world.occupant_at(map_id, cell)
		# 不检查支撑，不破坏墙：跨缺口在终点统一落地。
		if not world.in_bounds(map_id, cell) or world.is_solid(map_id, cell) or (not occupant.is_empty() and occupant != box_id):
			return _reject(state, "blocked_spring_path")
		path.append(cell)
	var destination: Vector3i = path.back()
	var next: Dictionary = state.duplicate(true)
	next.boxes[box_id] = destination
	return {"accepted": true, "reason": "", "state": next, "events": [{"type": "box_launched", "id": box_id, "map_id": map_id, "from": from, "to": destination, "path": path}]}

static func _bounded(value: Variant) -> bool:
	return (value is int or value is float) and float(value) == floor(float(value)) and value >= 1 and value <= 12

static func _reject(state: Dictionary, reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason, "state": state, "events": []}
