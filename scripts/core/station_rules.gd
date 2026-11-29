extends RefCounted
## 站位只翻译意图，原机关完成整个事务；不伪造角色或修改共享定义。
const Space = preload("res://scripts/core/cell_space.gd")
static func target(definition: Dictionary, station: Dictionary) -> Vector3i:
	if station.action == "wall_bomb": return Space.from_array(station.target_position)
	for feature: Dictionary in definition.features:
		if feature.id == station.get("target_id"): return Space.from_array(feature.position)
	return Space.from_array(station.position)

static func translate(definition: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	if command.size() != 2 or not command.get("station_id") is String: return {"ok":false, "reason":"invalid_station_command"}
	for station: Dictionary in definition.get("stations", []):
		if station.id != command.station_id: continue
		if station.map_id != state.active_map_id or Space.from_array(station.position) != state.actors[state.active_actor_id]: return {"ok":false,"reason":"not_on_station"}
		if station.action == "power_push": return {"ok":true,"command":{"type":"power_push"}}
		var delta: Vector3i = target(definition, station) - Space.from_array(station.position)
		for direction: String in Space.DIRECTIONS:
			if Space.DIRECTIONS[direction] == delta: return {"ok":true,"command":{"type":station.action,"direction":direction}}
		return {"ok":false,"reason":"invalid_station_target"}
	return {"ok":false,"reason":"unknown_station"}
