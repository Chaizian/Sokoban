class_name CellSpace
extends RefCounted
## 逻辑轴(x,y,h)与Godot轴(X,Y,Z)的唯一转换入口。
const UP_HEIGHT: Vector3i = Vector3i(0, 0, 1)
const DIRECTIONS: Dictionary = {"U": Vector3i(0, -1, 0), "D": Vector3i(0, 1, 0), "L": Vector3i(-1, 0, 0), "R": Vector3i(1, 0, 0)}

static func from_array(position: Array) -> Vector3i:
	return Vector3i(int(position[0]), int(position[1]), int(position[2]))

static func to_array(position: Vector3i) -> Array[int]:
	return [position.x, position.y, position.z]

static func world_center(position: Vector3i) -> Vector3:
	return Vector3(position.x + 0.5, position.z + 0.5, position.y + 0.5)

static func contains(bounds: Dictionary, position: Vector3i) -> bool:
	return position.x >= 0 and position.x < int(bounds.width) and position.y >= 0 and position.y < int(bounds.depth) and position.z >= int(bounds.min_h) and position.z < int(bounds.min_h) + int(bounds.height)

static func index(bounds: Dictionary, position: Vector3i) -> int:
	return ((position.z - int(bounds.min_h)) * int(bounds.depth) + position.y) * int(bounds.width) + position.x
