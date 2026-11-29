class_name VoxelWorld
extends RefCounted
## 每个事务/查询独立建立派生缓存；缓存不进入RuntimeState或历史。
const Space = preload("res://scripts/core/cell_space.gd")
const KINDS: Array[String] = ["air", "stone", "wall", "breakable", "lava", "frost", "pond", "glacier"]
var _maps: Dictionary = {}
var _cells: Dictionary = {}
var _actor_maps: Dictionary = {}
var _rock_maps: Dictionary = {}
var _box_maps: Dictionary = {}
var _state: Dictionary
var _nozzles: Dictionary = {}
var _ladders: Array = []
var _root_id: String

func _init(definition: Dictionary, state: Dictionary) -> void:
	if definition.required_features.has("hazard_jets"):
		for hazard: Dictionary in definition.hazards:
			_nozzles[hazard.map_id + str(Space.from_array(hazard.position))] = true
	_ladders = definition.get("ladders", [])
	_state = state
	_root_id = definition.root_map_id
	for map: Dictionary in definition.maps:
		_maps[map.id] = map.bounds
		var grid := PackedInt32Array()
		grid.resize(int(map.bounds.width) * int(map.bounds.depth) * int(map.bounds.height))
		for voxel: Dictionary in map.voxels:
			grid[Space.index(map.bounds, Space.from_array(voxel.position))] = KINDS.find(voxel.kind)
		var overrides: Dictionary = state.get("cell_overrides", {}).get(map.id, {})
		for position: Vector3i in overrides:
			if Space.contains(map.bounds, position):
				grid[Space.index(map.bounds, position)] = KINDS.find(overrides[position])
		_cells[map.id] = grid
	for actor: Dictionary in definition.actors:
		_actor_maps[actor.id] = actor.map_id
	for box: Dictionary in definition.boxes:
		_box_maps[box.id] = box.map_id

	for rock: Dictionary in definition.get("rocks", []):
		_rock_maps[rock.id] = rock.map_id

func rock_at(map_id: String, position: Vector3i) -> String:
	for id: String in _state.get("rocks", {}):
		if _rock_maps.get(id, _root_id) == map_id and _state.rocks[id] == position:
			return id
	return ""

func in_bounds(map_id: String, position: Vector3i) -> bool:
	return _maps.has(map_id) and Space.contains(_maps[map_id], position)

func cell_at(map_id: String, position: Vector3i) -> String:
	if not in_bounds(map_id, position):
		return "air"
	var grid: PackedInt32Array = _cells[map_id]
	return KINDS[grid[Space.index(_maps[map_id], position)]]

func is_solid(map_id: String, position: Vector3i) -> bool:
	return cell_at(map_id, position) != "air" or not rock_at(map_id, position).is_empty()

func box_at(map_id: String, position: Vector3i) -> String:
	for id: String in _state.boxes:
		if _box_maps.get(id, _root_id) == map_id and _state.boxes[id] == position:
			return id
	return ""

func occupant_at(map_id: String, position: Vector3i) -> String:
	for id: String in _state.actors:
		if _actor_maps.get(id, _root_id) == map_id and _state.actors[id] == position:
			return id
	var rock: String = rock_at(map_id, position)
	return rock if not rock.is_empty() else box_at(map_id, position)

func has_support(map_id: String, position: Vector3i) -> bool:
	var below: Vector3i = position - Space.UP_HEIGHT
	if _nozzles.has(map_id + str(below)):
		return false
	return is_solid(map_id, below) or not box_at(map_id, below).is_empty()

func ladder_top(map_id: String, position: Vector3i) -> bool:
	for ladder: Dictionary in _ladders:
		if ladder.map_id == map_id and Space.from_array(ladder.position) + Space.UP_HEIGHT == position and cell_at(map_id, position - Space.UP_HEIGHT) == "wall": return true
	return false

func ladder_entry(map_id: String, wall: Vector3i, direction: Vector3i) -> bool:
	for ladder: Dictionary in _ladders:
		if ladder.map_id == map_id and Space.from_array(ladder.position) == wall and Space.DIRECTIONS[ladder.direction] == direction: return true
	return false
