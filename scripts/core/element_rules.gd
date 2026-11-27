class_name ElementRules
extends RefCounted
## 单次六面接触反应；只读取输入快照，产物不再作为反应源。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")
const FACES: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

static func resolve(definition: Dictionary, state: Dictionary, events: Array[Dictionary] = []) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var output: Array[Dictionary] = events.duplicate(true)
	if not definition.required_features.has("water_elements") and not definition.required_features.has("fire_elements") and not definition.required_features.has("ice_elements"): 
		return {"state": next, "events": output}
	var world := World.new(definition, state)
	var sources: Array = definition.boxes.duplicate()
	sources.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	var targets: Dictionary = {}
	for box: Dictionary in sources:
		var element: String = box.get("element", "none")
		if element not in ["water", "fire", "ice"] or not definition.required_features.has(element + "_elements"): continue
		for offset: Vector3i in FACES:
			var cell: Vector3i = state.boxes[box.id] + offset
			var kind: String = world.cell_at(box.map_id, cell)
			var thermal: bool = definition.required_features.has("ice_elements") and kind in ["frost", "pond", "glacier"]
			if not ((element == "water" and kind == "lava") or (element == "fire" and kind == "frost") or (thermal and element in ["fire", "ice"])): continue
			if not targets.has(box.map_id): targets[box.map_id] = {}
			# 多源接触同格时，以最小稳定箱ID作为事件来源。
			if not targets[box.map_id].has(cell): targets[box.map_id][cell] = {}
			if not targets[box.map_id][cell].has(element): targets[box.map_id][cell][element] = box.id
	var maps: Array = targets.keys()
	maps.sort()
	for map_id: String in maps:
		var cells: Array = targets[map_id].keys()
		cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
			return a.z < b.z or (a.z == b.z and (a.y < b.y or (a.y == b.y and a.x < b.x))))
		for cell: Vector3i in cells:
			var kind: String = world.cell_at(map_id, cell)
			var sources_at: Dictionary = targets[map_id][cell]
			if sources_at.has("fire") and sources_at.has("ice"):
				output.append({"type": "element_conflict", "map_id": map_id, "position": cell})
				continue
			var element: String = sources_at.keys()[0]
			var product: String = "air" if kind == "frost" else "stone"
			if kind in ["pond", "glacier"]: product = "glacier" if element == "ice" else "pond"
			elif element == "ice": continue
			if kind == product: continue
			next.cell_overrides[map_id][cell] = product
			output.append({"type": ("voxel_frozen" if product == "glacier" else "voxel_melted") if kind in ["pond", "glacier"] else ("voxel_melted" if product == "air" else "voxel_cooled"), "map_id": map_id, "position": cell, "kind": product, "source_id": sources_at[element]})
	return {"state": next, "events": output}

static func lava_contacts(definition: Dictionary, state: Dictionary) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	if not definition.required_features.has("water_elements") and not definition.required_features.has("ice_elements"): return contacts
	var world := World.new(definition, state)
	for group: String in ["actors", "boxes"]:
		for entity: Dictionary in definition[group]:
			if world.cell_at(entity.map_id, state[group][entity.id] - Space.UP_HEIGHT) in (["lava"] if definition.required_features.has("water_elements") else []) + (["pond"] if definition.required_features.has("ice_elements") else []):
				contacts.append({"id": entity.id, "map_id": entity.map_id})
	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	return contacts
