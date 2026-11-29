class_name RuleEngine
extends RefCounted

const Goals = preload("res://scripts/core/goal_rules.gd")
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const HeightRules = preload("res://scripts/core/height_rules.gd")

static func build_initial_state(definition: Dictionary) -> Dictionary:
	var state: Dictionary = {"actors": {}, "boxes": {}, "action_count": 0, "move_count": 0, "push_count": 0, "pull_count": 0, "item_use_count": 0, "completed": false, "failed": false, "status": "playing", "active_actor_id": definition.active_actor_id, "active_map_id": definition.root_map_id, "cell_overrides": {}, "level_hash": Codec.content_hash(definition)}
	if definition.required_features.has("glue_boxes"):
		state["glue_groups"] = {}
	if definition.required_features.has("power_resources"):
		state["power_boost"] = {}
		state["collected_pickups"] = []
		for actor: Dictionary in definition.actors: state.power_boost[actor.id] = false
	if definition.required_features.has("voxel_collapse") or definition.required_features.has("power_resources"):
		state["inventory"] = definition.initial_inventory.duplicate(true)
	for map: Dictionary in definition.maps:
		state.cell_overrides[map.id] = {}
	for actor: Dictionary in definition.actors:
		state.actors[actor.id] = Space.from_array(actor.position)
	for box: Dictionary in definition.boxes:
		state.boxes[box.id] = Space.from_array(box.position)
	if definition.required_features.has("falling_rocks"):
		state["rocks"] = {}
		for rock: Dictionary in definition.rocks:
			state.rocks[rock.id] = Space.from_array(rock.position)
	if definition.required_features.has("automatic_mechanisms"):
		state["automatic_consumed"] = []
		state["spring_contacts"] = {}
		var normalized: Dictionary = load("res://scripts/core/automatic_rules.gd").resolve(definition, state)
		if not normalized.ok: state["initial_error"] = normalized.reason
		else: state = normalized.state
	return state

static func apply_command(definition: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	if state.completed or state.get("failed", false):
		return _rejected(state, "completed" if state.completed else "failed")
	if definition.required_features.has("automatic_mechanisms"):
		return load("res://scripts/core/automatic_rules.gd").apply_command(definition, state, command)
	if definition.required_features.has("explicit_controls"):
		if command.get("type") in ["spring", "glue", "magnet", "wall_bomb", "power_push"]:
			return _rejected(state, "station_required")
		if command.get("type") is String and command.get("type") == "operate":
			var translated: Dictionary = load("res://scripts/core/station_rules.gd").translate(definition, state, command)
			if not translated.ok: return _rejected(state, translated.reason)
			var result: Dictionary = HeightRules.apply_command(definition, state, translated.command)
			if result.accepted: load("res://scripts/core/power_rules.gd").collect(definition, state, result.state, result.events)
			return result
	if command.get("type") == "power_push" and not definition.required_features.has("voxel_height"):
		return load("res://scripts/core/power_rules.gd").activate(definition, state, command)
	if definition.required_features.has("voxel_height"):
		var result: Dictionary = HeightRules.apply_command(definition, state, command)
		if result.accepted: load("res://scripts/core/power_rules.gd").collect(definition, state, result.state, result.events)
		return result
	if command.size() != 2 or command.get("type") != "move" or not Space.DIRECTIONS.has(command.get("direction")):
		return _rejected(state, "unsupported_command")
	var world := World.new(definition, state)
	var direction: Vector3i = Space.DIRECTIONS[command.direction]
	var map_id: String = state.active_map_id
	var actor_id: String = state.active_actor_id
	var from: Vector3i = state.actors[actor_id]
	var destination: Vector3i = from + direction
	if not world.in_bounds(map_id, destination) or world.is_solid(map_id, destination):
		return _rejected(state, "blocked_wall")
	var box_id: String = world.box_at(map_id, destination)
	var beyond: Vector3i = destination + direction
	if not box_id.is_empty():
		if not can_hand_push(definition, actor_id, box_id, state):
			return _rejected(state, "insufficient_strength")
		if not world.occupant_at(map_id, destination + Space.UP_HEIGHT).is_empty():
			return _rejected(state, "loaded_box")
		if not world.in_bounds(map_id, beyond) or world.is_solid(map_id, beyond) or not world.occupant_at(map_id, beyond).is_empty():
			return _rejected(state, "blocked_box")
		if not world.has_support(map_id, beyond):
			return _rejected(state, "unsupported_cell")
	if box_id.is_empty() and not world.occupant_at(map_id, destination).is_empty():
		return _rejected(state, "blocked_actor")
	if not world.has_support(map_id, destination):
		return _rejected(state, "unsupported_cell")
	var next: Dictionary = state.duplicate(true)
	var events: Array[Dictionary] = []
	next.actors[actor_id] = destination
	next.action_count += 1
	next.move_count += 1
	events.append({"type": "player_moved", "id": actor_id, "map_id": map_id, "from": from, "to": destination})
	if not box_id.is_empty():
		next.boxes[box_id] = beyond
		next.push_count += 1
		events.append({"type": "box_pushed", "id": box_id, "map_id": map_id, "from": destination, "to": beyond})
	if next.has("power_boost") and not box_id.is_empty():
		for box: Dictionary in definition.boxes:
			if box.id == box_id and box.weight == 2: next.power_boost[actor_id] = false
	load("res://scripts/core/power_rules.gd").collect(definition, state, next, events)
	next.completed = _solved(definition, next)
	next.status = "completed" if next.completed else "playing"
	if next.completed:
		events.append({"type": "completed"})
	return {"accepted": true, "reason": "", "state": next, "events": events, "completed": next.completed, "is_push": not box_id.is_empty(), "key_action": not box_id.is_empty()}

static func fingerprint(state: Dictionary) -> String:
	return Codec.fingerprint(state)

static func _solved(definition: Dictionary, state: Dictionary) -> bool:
	return Goals.all_matched(definition, state)

static func _rejected(state: Dictionary, reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason, "state": state, "events": [], "completed": state.completed, "is_push": false, "key_action": false}

## 静态质量与力量只读定义，不复制进运行态；其他运输机制不调用此判定。
static func can_hand_push(definition: Dictionary, actor_id: String, box_id: String, state: Dictionary = {}) -> bool:
	var strength: int = 1
	var weight: int = 1
	for actor: Dictionary in definition.actors:
		if actor.id == actor_id: strength = int(actor.base_strength); break
	for box: Dictionary in definition.boxes:
		if box.id == box_id: weight = int(box.weight); break
	return weight <= strength + (1 if state.get("power_boost", {}).get(actor_id, false) else 0)
