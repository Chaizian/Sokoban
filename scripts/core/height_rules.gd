extends RefCounted
## 显式能力隔离高度动作；第一章仍完整沿用传统规则。
const Goals = preload("res://scripts/core/goal_rules.gd")
const Space = preload("res://scripts/core/cell_space.gd")
const Hazard = preload("res://scripts/core/hazard_field.gd")
const World = preload("res://scripts/core/voxel_world.gd")

static func apply_command(definition: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	var power: bool = command == {"type":"power_push"}
	if not power and (command.size() != 2 or command.get("type") not in ["move", "climb", "wall_bomb", "glue", "spring", "magnet"] or not Space.DIRECTIONS.has(command.get("direction"))):
		return _reject(state, "unsupported_command")
	if command.type == "glue" and not definition.required_features.has("glue_boxes"):
		return _reject(state, "unsupported_command")
	if command.type == "spring" and not definition.required_features.has("spring_walls"):
		return _reject(state, "unsupported_command")
	if command.type == "wall_bomb" and not definition.required_features.has("voxel_collapse"):
		return _reject(state, "unsupported_command")
	var world := World.new(definition, state)
	var map_id: String = state.active_map_id
	var actor_id: String = state.active_actor_id
	var from: Vector3i = state.actors[actor_id]
	var direction: Vector3i = Vector3i.ZERO if power else Space.DIRECTIONS[command.direction]
	var destination: Vector3i = from + direction
	var contextual: bool = definition.required_features.has("contextual_climbing")
	var climbed: bool = false
	var box_id: String = ""
	var glue_result: Dictionary = {}
	var spring_result: Dictionary = {}
	var magnet_result: Dictionary = {}
	if power:
		var prepared: Dictionary = load("res://scripts/core/power_rules.gd").activate(definition, state, command)
		if not prepared.accepted: return prepared
	elif command.type == "magnet":
		magnet_result = load("res://scripts/core/magnet_rules.gd").prepare(definition, state, command)
		if not magnet_result.accepted: return _reject(state, magnet_result.reason)
	elif command.type == "glue":
		glue_result = load("res://scripts/core/glue_rules.gd").prepare(definition, state, command)
		if not glue_result.accepted: return _reject(state, glue_result.reason)
	elif command.type == "spring":
		spring_result = load("res://scripts/core/spring_rules.gd").prepare(definition, state, command)
		if not spring_result.accepted: return _reject(state, spring_result.reason)
	elif command.type == "wall_bomb":
		if world.cell_at(map_id, destination) != "breakable":
			return _reject(state, "invalid_bomb_center")
		if state.inventory[actor_id].wall_bomb <= 0:
			return _reject(state, "no_wall_bomb")
	elif command.type == "climb":
		if contextual: return _reject(state, "unsupported_command")
		if world.cell_at(map_id, destination) == "wall":
			return _reject(state, "unclimbable_wall")
		if not world.has_support(map_id, destination + Space.UP_HEIGHT):
			return _reject(state, "no_step")
		if not _free(world, map_id, from + Space.UP_HEIGHT) or not _free(world, map_id, destination + Space.UP_HEIGHT):
			return _reject(state, "blocked_climb")
		destination += Space.UP_HEIGHT
	else:
		if contextual:
			var target_box: String = world.box_at(map_id, destination)
			var behind: Vector3i = destination + direction
			var fixed_block: bool = world.in_bounds(map_id, behind) and world.cell_at(map_id, behind) in ["wall", "stone", "breakable", "frost", "glacier"]
			var terrain_step: bool = world.cell_at(map_id, destination) in ["stone", "breakable", "frost", "glacier"] or not world.rock_at(map_id, destination).is_empty()
			var ladder_step: bool = world.cell_at(map_id, destination) == "wall" and world.ladder_entry(map_id, destination, direction)
			if (not target_box.is_empty() and fixed_block) or terrain_step or ladder_step:
				if not _free(world, map_id, from + Space.UP_HEIGHT) or not _free(world, map_id, destination + Space.UP_HEIGHT): return _reject(state, "blocked_climb")
				if not world.has_support(map_id, destination + Space.UP_HEIGHT): return _reject(state, "no_step")
				destination += Space.UP_HEIGHT
				climbed = true
		if not world.in_bounds(map_id, destination) or world.is_solid(map_id, destination):
			return _reject(state, "blocked_wall")
		box_id = world.box_at(map_id, destination)
		if not box_id.is_empty():
			for bonded: Dictionary in state.get("glue_groups", {}).values():
				if bonded.members.has(box_id):
					if definition.required_features.has("weighted_boxes"): return _reject(state, "group_requires_transport")
					return _reject(state, "glued_box" if not str(bonded.anchor).is_empty() else "group_too_heavy")
			if not load("res://scripts/core/rule_engine.gd").can_hand_push(definition, actor_id, box_id, state):
				return _reject(state, "insufficient_strength")
			if not world.occupant_at(map_id, destination + Space.UP_HEIGHT).is_empty():
				return _reject(state, "loaded_box")
			if not _free(world, map_id, destination + direction):
				return _reject(state, "blocked_box")
		elif not world.occupant_at(map_id, destination).is_empty():
			return _reject(state, "blocked_actor")
		if world.cell_at(map_id, destination - Space.UP_HEIGHT) == "wall" and not (contextual and world.ladder_top(map_id, destination)):
			return _reject(state, "unclimbable_wall")
	var next: Dictionary = state.duplicate(true)
	var events: Array[Dictionary] = []
	next.action_count += 1
	if power:
		next.inventory[actor_id].power_charge -= 1
		next.power_boost[actor_id] = true
		next.item_use_count += 1
		events.append({"type":"power_activated", "id":actor_id})
	elif command.type == "magnet":
		next.boxes = magnet_result.state.boxes.duplicate(true)
		events.append_array(magnet_result.events)
	elif command.type == "glue":
		next.glue_groups = glue_result.state.glue_groups.duplicate(true)
		events.append_array(glue_result.events)
	elif command.type == "spring":
		next.boxes = spring_result.state.boxes.duplicate(true)
		next.cell_overrides = spring_result.state.cell_overrides.duplicate(true)
		events.append_array(spring_result.events)
	elif command.type == "wall_bomb":
		next.inventory[actor_id].wall_bomb -= 1
		next.item_use_count += 1
		# 固定顺序；只破坏同高十字范围，随后交给公共重力统一结算。
		var affected: Array[Vector3i] = [destination]
		for offset: Vector3i in Space.DIRECTIONS.values():
			affected.append(destination + offset)
		for cell: Vector3i in affected:
			if world.cell_at(map_id, cell) == "breakable":
				next.cell_overrides[map_id][cell] = "air"
				events.append({"type": "voxel_destroyed", "map_id": map_id, "position": cell, "kind": "breakable"})
	else:
		next.actors[actor_id] = destination
		next.move_count += 1
		events.append({"type": "player_climbed" if climbed or command.type == "climb" else "player_moved", "id": actor_id, "map_id": map_id, "from": from, "to": destination})
	if not box_id.is_empty():
		next.boxes[box_id] = destination + direction
		next.push_count += 1
		if next.has("power_boost"):
			for box: Dictionary in definition.boxes:
				if box.id == box_id and box.weight == 2: next.power_boost[actor_id] = false
		events.append({"type": "box_pushed", "id": box_id, "map_id": map_id, "from": destination, "to": destination + direction})
	if definition.required_features.has("ice_floors") or definition.required_features.has("ice_elements"):
		var sliding: Dictionary = load("res://scripts/core/ice_rules.gd").resolve(definition, next, events)
		next = sliding.state
		events = sliding.events
	if definition.required_features.has("portal_tiles"):
		var transit: Dictionary = load("res://scripts/core/portal_rules.gd").resolve(definition, next, events)
		if not transit.accepted: return _reject(state, transit.reason)
		next = transit.state
		events = transit.events
	if definition.required_features.has("glue_boxes") and next.get("glue_groups", {}).values().any(func(g: Dictionary) -> bool: return g.has("turns_left")):
		var timed: Dictionary = load("res://scripts/core/glue_timer.gd").advance(definition, next, events)
		next = timed.state
		events = timed.events
	if definition.required_features.has("fire_elements") or definition.required_features.has("ice_elements"):
		# 只为火开启稳定循环；每轮必须减少冰障或降低实体，预算封顶。
		var stable: bool = false
		var budget: int = 1
		for map: Dictionary in definition.maps: budget += map.voxels.size()
		budget = mini(budget, 4096)
		var seen: Dictionary = {}
		for iteration: int in range(budget):
			if definition.required_features.has("ice_elements"):
				var fingerprint: String = load("res://scripts/core/state_codec.gd").fingerprint(next)
				if seen.has(fingerprint): return _reject(state, "element_resolution_cycle")
				seen[fingerprint] = true
			var before: Dictionary = next.duplicate(true)
			var reacted: Dictionary = load("res://scripts/core/element_rules.gd").resolve(definition, next, events)
			next = reacted.state
			events = reacted.events
			_settle(definition, next, events)
			if next.failed:
				stable = true
				break
			if next == before:
				stable = true
				break
		if not stable: return _reject(state, "element_resolution_budget")
		if not next.failed:
			var contacts: Array = load("res://scripts/core/element_rules.gd").lava_contacts(definition, next)
			if not contacts.is_empty(): _fail(next, events, "lava_contact", contacts[0].id)
	else:
		if definition.required_features.has("water_elements"):
			var cooled: Dictionary = load("res://scripts/core/element_rules.gd").resolve(definition, next, events)
			next = cooled.state
			events = cooled.events
		_settle(definition, next, events)
		if definition.required_features.has("water_elements"):
			var cooled: Dictionary = load("res://scripts/core/element_rules.gd").resolve(definition, next, events)
			next = cooled.state
			events = cooled.events
			if not next.failed:
				var contacts: Array = load("res://scripts/core/element_rules.gd").lava_contacts(definition, next)
				if not contacts.is_empty(): _fail(next, events, "lava_contact", contacts[0].id)
	if not next.failed and definition.required_features.has("hazard_jets"):
		for actor: Dictionary in definition.actors:
			if Hazard.cells(definition, next, actor.map_id).has(next.actors[actor.id]):
				_fail(next, events, "hazard_contact", actor.id)
				break
	next.completed = false
	if not next.failed:
		next.completed = Goals.all_matched(definition, next)
	next.status = "failed" if next.failed else ("completed" if next.completed else "playing")
	if next.completed:
		events.append({"type": "completed"})
	return {"accepted": true, "reason": "", "state": next, "events": events, "completed": next.completed, "is_push": not box_id.is_empty(), "key_action": climbed or not box_id.is_empty() or command.type in ["power_push", "climb", "wall_bomb", "spring", "glue", "magnet"] or next.failed or events.any(func(e: Dictionary) -> bool: return e.type == "entity_teleported")}

static func _free(world: RefCounted, map_id: String, position: Vector3i) -> bool:
	return world.in_bounds(map_id, position) and not world.is_solid(map_id, position) and world.occupant_at(map_id, position).is_empty()

static func _settle(definition: Dictionary, state: Dictionary, events: Array[Dictionary]) -> void:
	var entities: Array[Dictionary] = []
	for group: String in (["actors", "boxes", "rocks"] if definition.required_features.has("falling_rocks") else ["actors", "boxes"]):
		for entity: Dictionary in definition[group]:
			if group == "boxes":
				var grouped: bool = false
				for bonded: Dictionary in state.get("glue_groups", {}).values():
					if bonded.members.has(entity.id): grouped = true; break
				if grouped: continue
			entities.append({"id": entity.id, "map_id": entity.map_id, "group": group, "height": state[group][entity.id].z})
	for id: String in state.get("glue_groups", {}):
		var members: Array = state.glue_groups[id].members
		var height: int = state.boxes[members[0]].z
		for member: String in members: height = mini(height, state.boxes[member].z)
		entities.append({"id": id, "map_id": state.active_map_id, "group": "glue_groups", "height": height})
	# 自下而上，ID打破同高平局；不依赖JSON实体顺序。
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.height < b.height or (a.height == b.height and a.id < b.id))
	for entity: Dictionary in entities:
		if entity.group == "glue_groups":
			var fall: Dictionary = load("res://scripts/core/glue_rules.gd").fall_group(definition, state, entity.id)
			state.boxes = fall.state.boxes.duplicate(true)
			state.cell_overrides = fall.state.cell_overrides.duplicate(true)
			events.append_array(fall.events)
			if fall.failed:
				_fail(state, events, fall.reason, fall.id)
				return
			continue
		var start: Vector3i = state[entity.group][entity.id]
		var position: Vector3i = start
		var world := World.new(definition, state)
		while true:
			if world.has_support(entity.map_id, position):
				var contact: Vector3i = position - Space.UP_HEIGHT
				if entity.group in ["boxes", "rocks"] and position.z < start.z and definition.required_features.has("impact_breaking") and world.cell_at(entity.map_id, contact) == "breakable":
					var cells: Array[Vector3i] = [contact]
					var broken: Dictionary = load("res://scripts/core/impact_rules.gd").break_cells(definition, state, entity.map_id, cells, "impact_fall")
					state.cell_overrides = broken.state.cell_overrides.duplicate(true)
					events.append_array(broken.events)
					world = World.new(definition, state)
					continue
				break
			var below: Vector3i = position - Space.UP_HEIGHT
			if not world.in_bounds(entity.map_id, below):
				_fail(state, events, "fell_out", entity.id)
				return
			# 喷口不提供支撑，但仍是固定实体，禁止重力穿入。
			if world.is_solid(entity.map_id, below):
				_fail(state, events, "blocked_fall", entity.id)
				return
			if not world.occupant_at(entity.map_id, below).is_empty():
				_fail(state, events, "crushed", entity.id)
				return
			position = below
			state[entity.group][entity.id] = position
		if position != start:
			events.append({"type": "entity_fell", "id": entity.id, "map_id": entity.map_id, "from": start, "to": position})
		if entity.group == "actors" and world.cell_at(entity.map_id, position - Space.UP_HEIGHT) == "wall" and not (definition.required_features.has("contextual_climbing") and world.ladder_top(entity.map_id, position)):
			_fail(state, events, "invalid_landing", entity.id)
			return

static func _fail(state: Dictionary, events: Array[Dictionary], reason: String, id: String) -> void:
	state.failed = true
	events.append({"type": "failed", "reason": reason, "id": id})

static func _reject(state: Dictionary, reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason, "state": state, "events": [], "completed": false, "is_push": false, "key_action": false}
