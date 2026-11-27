class_name HazardField
extends RefCounted
## 只读派生射线；遮挡格与喷口本格均不属于危险区。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")
static func cells(definition: Dictionary, state: Dictionary, map_id: String) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	if not definition.required_features.has("hazard_jets"):
		return result
	var world := World.new(definition, state)
	for hazard: Dictionary in definition.hazards:
		if hazard.map_id != map_id:
			continue
		var position: Vector3i = Space.from_array(hazard.position)
		var direction: Vector3i = Space.DIRECTIONS[hazard.direction]
		for step: int in range(int(hazard.range)):
			position += direction
			if not world.in_bounds(map_id, position) or world.is_solid(map_id, position) or not world.box_at(map_id, position).is_empty():
				break
			if not result.has(position):
				result.append(position)
	return result
