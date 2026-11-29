extends RefCounted
## 纯数据自动结算。所有阶段共享权威态，外层事务统一提交或回滚。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")
const Height = preload("res://scripts/core/height_rules.gd")
const Glue = preload("res://scripts/core/glue_rules.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Goals = preload("res://scripts/core/goal_rules.gd")
const CLOCKWISE: Dictionary = {"U":"R", "R":"D", "D":"L", "L":"U"}

static func slots(feature: Dictionary) -> Array[Vector3i]:
	var first: Vector3i = Space.from_array(feature.position) + Space.DIRECTIONS[feature.direction]
	return [first, first + Space.DIRECTIONS[CLOCKWISE[feature.direction]]]

static func apply_command(definition: Dictionary, state: Dictionary, command: Dictionary, resolution_budget: int = 256) -> Dictionary:
	if command.get("type") not in ["move", "operate"]: return Height._reject(state, "automatic_command_required")
	var translated: Dictionary = command
	if command.get("type") == "operate":
		var selection: Dictionary = load("res://scripts/core/station_rules.gd").translate(definition, state, command)
		if not selection.ok: return Height._reject(state, selection.reason)
		if selection.command.type != "wall_bomb": return Height._reject(state, "automatic_command_required")
		translated = selection.command
	var working: Dictionary = state.duplicate(true)
	var charged: bool = false
	if command.get("type") == "move" and definition.required_features.has("power_resources") and Space.DIRECTIONS.has(command.get("direction")):
		var world := World.new(definition, working)
		var id: String = world.box_at(state.active_map_id, state.actors[state.active_actor_id] + Space.DIRECTIONS[command.direction])
		if not id.is_empty() and not load("res://scripts/core/rule_engine.gd").can_hand_push(definition, state.active_actor_id, id, state) and working.inventory[state.active_actor_id].power_charge > 0:
			working.power_boost[state.active_actor_id] = true
			charged = true
	var base: Dictionary = Height.apply_command(definition, working, translated)
	if not base.accepted: return Height._reject(state, base.reason)
	if charged and not base.is_push: base.state.power_boost = state.power_boost.duplicate(true)
	if charged and base.is_push:
		base.state.inventory[state.active_actor_id].power_charge -= 1
		base.state.item_use_count += 1
	var settled: Dictionary = resolve(definition, base.state, resolution_budget)
	if not settled.ok: return Height._reject(state, settled.reason)
	base.state = settled.state
	base.events = base.events.filter(func(e: Dictionary) -> bool: return e.type != "completed")
	base.events.append_array(settled.events)
	load("res://scripts/core/power_rules.gd").collect(definition, state, base.state, base.events)
	base.completed = base.state.completed
	if base.completed: base.events.append({"type":"completed"})
	return base

static func resolve(definition: Dictionary, state: Dictionary, budget: int = 256) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var events: Array[Dictionary] = []
	var seen: Dictionary = {}
	for iteration: int in range(clampi(budget,0,256)):
		var key: String = Codec.fingerprint(next)
		if seen.has(key): return {"ok":false, "reason":"automatic_cycle"}
		seen[key] = true
		var before: Dictionary = next.duplicate(true)
		var event_start: int = events.size()
		var reaction: Dictionary = load("res://scripts/core/element_rules.gd").resolve(definition, next, events)
		next = reaction.state
		events = reaction.events
		Height._settle(definition, next, events)
		if next.failed: return {"ok":false, "reason":_failure(events)}
		_glue(definition, next, events)
		var spring: Dictionary = _springs(definition, next, events)
		if not spring.ok: return spring
		next = spring.state
		_magnets(definition, next, events)
		var motion: Array[Dictionary] = []
		motion.assign(events.slice(event_start))
		if definition.required_features.has("ice_floors") or definition.required_features.has("ice_elements"):
			var slid: Dictionary = load("res://scripts/core/ice_rules.gd").resolve(definition, next, motion)
			next = slid.state
			motion = slid.events
		if definition.required_features.has("portal_tiles"):
			var transit: Dictionary = load("res://scripts/core/portal_rules.gd").resolve(definition, next, motion)
			if not transit.accepted: return {"ok":false,"reason":transit.reason}
			next = transit.state
			motion = transit.events
		if motion.size() > events.size() - event_start: events.append_array(motion.slice(events.size()-event_start))
		Height._settle(definition, next, events)
		if next.failed: return {"ok":false,"reason":_failure(events)}
		if next == before:
			var contacts: Array = load("res://scripts/core/element_rules.gd").lava_contacts(definition, next)
			if not contacts.is_empty(): return {"ok":false,"reason":"lava_contact"}
			if definition.required_features.has("hazard_jets"):
				for actor: Dictionary in definition.actors:
					if load("res://scripts/core/hazard_field.gd").cells(definition,next,actor.map_id).has(next.actors[actor.id]): return {"ok":false,"reason":"hazard_contact"}
			next.completed = Goals.all_matched(definition, next)
			next.status = "completed" if next.completed else "playing"
			return {"ok":true,"state":next,"events":events}
	return {"ok":false,"reason":"automatic_budget"}

static func _failure(events: Array[Dictionary]) -> String:
	for event: Dictionary in events:
		if event.type == "failed": return event.reason
	return "unsafe_automatic_result"

static func _glue(definition: Dictionary, state: Dictionary, events: Array[Dictionary]) -> void:
	var features: Array = definition.features.duplicate()
	features.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.id < b.id)
	var claims: Dictionary = {}
	var snapshot := World.new(definition,state)
	for feature: Dictionary in features:
		if feature.kind != "glue" or state.automatic_consumed.has(feature.id): continue
		var pair: Array[Vector3i] = slots(feature)
		var a: String = snapshot.box_at(feature.map_id,pair[0])
		var b: String = snapshot.box_at(feature.map_id,pair[1])
		if a.is_empty() or b.is_empty(): continue
		for id: String in [a,b]: claims[id] = int(claims.get(id,0)) + 1
	for feature: Dictionary in features:
		if feature.kind != "glue" or state.automatic_consumed.has(feature.id): continue
		var world := World.new(definition, state)
		var pair: Array[Vector3i] = slots(feature)
		var a: String = world.box_at(feature.map_id, pair[0])
		var b: String = world.box_at(feature.map_id, pair[1])
		if a.is_empty() or b.is_empty() or not world.has_support(feature.map_id, pair[0]) or not world.has_support(feature.map_id, pair[1]): continue
		if claims.get(a,0) > 1 or claims.get(b,0) > 1: continue
		var ga: String = Glue._group(state, a)
		var gb: String = Glue._group(state, b)
		if feature.mode == "bond":
			if not ga.is_empty() or not gb.is_empty(): continue
			var members: Array = [a,b]
			members.sort()
			state.glue_groups[members[0]] = {"members":members,"anchor":""}
		else:
			if ga.is_empty() or ga != gb or state.glue_groups[ga].members.size() != 2: continue
			state.glue_groups.erase(ga)
		state.automatic_consumed.append(feature.id)
		state.automatic_consumed.sort()
		events.append({"type":"box_bonded" if feature.mode == "bond" else "box_released", "id":a,"map_id":feature.map_id,"members":[a,b]})

static func _springs(definition: Dictionary, state: Dictionary, events: Array[Dictionary]) -> Dictionary:
	var next: Dictionary = state
	var intents: Array[Dictionary] = []
	var claims: Dictionary = {}
	var destinations: Dictionary = {}
	for feature: Dictionary in definition.features:
		if feature.kind != "spring": continue
		var world := World.new(definition, state)
		var id: String = world.box_at(feature.map_id, Space.from_array(feature.position) + Space.DIRECTIONS[feature.direction])
		if id.is_empty(): next.spring_contacts.erase(feature.id); continue
		if next.spring_contacts.get(feature.id, "") == id: continue
		var launch: Dictionary = load("res://scripts/core/spring_rules.gd").launch(definition, state, feature)
		if not launch.accepted: continue
		var ids: Array[String] = Glue.members(state, id)
		for member: String in ids:
			claims[member] = int(claims.get(member,0)) + 1
			var target: Vector3i = launch.state.boxes[member]
			destinations[target] = int(destinations.get(target,0)) + 1
		intents.append({"feature":feature,"id":id,"ids":ids,"result":launch})
	for intent: Dictionary in intents:
		if intent.ids.any(func(id: String) -> bool: return claims[id] > 1 or destinations[intent.result.state.boxes[id]] > 1): continue
		for id: String in intent.ids: next.boxes[id] = intent.result.state.boxes[id]
		for map_id: String in intent.result.state.cell_overrides:
			for cell: Vector3i in intent.result.state.cell_overrides[map_id]:
				if intent.result.state.cell_overrides[map_id][cell] != state.cell_overrides[map_id].get(cell,"__none"):
					next.cell_overrides[map_id][cell] = intent.result.state.cell_overrides[map_id][cell]
		next.spring_contacts[intent.feature.id] = intent.id
		events.append_array(intent.result.events)
	return {"ok":true,"state":next}

## 只读候选意图；保留竞争项，提交时仍执行原资格和目的格冲突检查。
static func magnetic_intents(definition: Dictionary, state: Dictionary) -> Dictionary:
	var world := World.new(definition, state)
	var intents: Dictionary = {}
	for feature: Dictionary in definition.features:
		if feature.kind != "magnet": continue
		var axis: Vector3i = Space.DIRECTIONS[feature.direction]
		for distance: int in range(1,int(feature.get("range",3))+1):
			var at: Vector3i = Space.from_array(feature.position) + axis * distance
			if not world.in_bounds(feature.map_id, at) or world.is_solid(feature.map_id, at): break
			var id: String = world.box_at(feature.map_id, at)
			if id.is_empty():
				# 角色不屏蔽磁场；其占位仍在目的格校验中阻挡货物，不能吸穿人。
				continue
			var metal: bool = false
			for box: Dictionary in definition.boxes:
				if box.id == id: metal = box.get("material", "wood") == "metal"
			if metal and Glue._group(state,id).is_empty():
				if not intents.has(id): intents[id] = []
				intents[id].append({"feature_id":feature.id,"to":at-axis,"map_id":feature.map_id,"distance":distance})
			break
	return intents

static func _magnets(definition: Dictionary, state: Dictionary, events: Array[Dictionary]) -> void:
	var world := World.new(definition, state)
	var intents: Dictionary = magnetic_intents(definition, state)
	var destinations: Dictionary = {}
	var eligible: Dictionary = {}
	for id: String in intents:
		if intents[id].size() != 1: continue
		var intent: Dictionary = intents[id][0]
		var at: Vector3i = intent.to
		if intent.distance == 1 or not world.has_support(intent.map_id,at) or world.is_solid(intent.map_id,at) or not world.occupant_at(intent.map_id,at).is_empty() or not world.occupant_at(intent.map_id,state.boxes[id]+Space.UP_HEIGHT).is_empty(): continue
		eligible[id] = true
		destinations[at] = int(destinations.get(at,0)) + 1
	for id: String in intents:
		if intents[id].size() != 1: continue
		var intent: Dictionary = intents[id][0]
		if not eligible.has(id) or destinations.get(intent.to,0) != 1: continue
		var from: Vector3i = state.boxes[id]
		state.boxes[id] = intent.to
		events.append({"type":"box_moved","id":id,"map_id":intent.map_id,"from":from,"to":intent.to})
