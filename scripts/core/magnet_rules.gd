extends RefCounted
## 磁力只准备单箱位移，后续效果由公共事务结算。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")

static func prepare(definition: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	if not definition.required_features.has("magnetic_tools"): return _reject(state, "unsupported_command")
	var map_id: String = state.active_map_id
	var anchor: Vector3i = state.actors[state.active_actor_id] + Space.DIRECTIONS[command.direction]
	var magnet: Dictionary = {}
	for feature: Dictionary in definition.features:
		if feature.kind == "magnet" and feature.map_id == map_id and Space.from_array(feature.position) == anchor: magnet = feature; break
	if magnet.is_empty(): return _reject(state, "no_magnet")
	var world := World.new(definition, state)
	var axis: Vector3i = Space.DIRECTIONS[magnet.direction]
	for distance: int in range(1, 4):
		var position: Vector3i = anchor + axis * distance
		if not world.in_bounds(map_id, position) or world.is_solid(map_id, position): return _reject(state, "blocked_magnet_ray")
		var id: String = world.box_at(map_id, position)
		if id.is_empty():
			if not world.occupant_at(map_id, position).is_empty(): return _reject(state, "blocked_magnet_ray")
			continue
		var metal: bool = false
		for box: Dictionary in definition.boxes:
			if box.id == id: metal = box.get("material", "wood") == "metal"
		if not metal: return _reject(state, "blocked_magnet_ray")
		for group: Dictionary in state.get("glue_groups", {}).values():
			if group.members.has(id): return _reject(state, "glued_box")
		if not world.occupant_at(map_id, position + Space.UP_HEIGHT).is_empty(): return _reject(state, "loaded_box")
		if distance == 1 and magnet.mode == "attract": return _reject(state, "magnet_too_close")
		var destination: Vector3i = position + axis * (-1 if magnet.mode == "attract" else 1)
		if not world.in_bounds(map_id, destination) or world.is_solid(map_id, destination) or not world.occupant_at(map_id, destination).is_empty(): return _reject(state, "blocked_magnet_destination")
		var next: Dictionary = state.duplicate(true)
		next.boxes[id] = destination
		return {"accepted": true, "state": next, "events": [{"type": "magnet_activated", "id": magnet.id, "map_id": map_id, "position": anchor, "mode": magnet.mode}, {"type": "box_moved", "id": id, "map_id": map_id, "from": position, "to": destination}]}
	return _reject(state, "no_magnet_cargo")

static func _reject(state: Dictionary, reason: String) -> Dictionary:
	return {"accepted": false, "state": state, "reason": reason}
