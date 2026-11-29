extends RefCounted
const Space = preload("res://scripts/core/cell_space.gd")
static func activate(definition: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	var reason: String = ""
	var id: String = state.active_actor_id
	if command != {"type":"power_push"} or not definition.required_features.has("power_resources"): reason = "unsupported_command"
	elif not definition.actors.any(func(a: Dictionary) -> bool: return a.id == id and a.abilities.has("power_push")): reason = "power_not_permitted"
	elif state.power_boost[id]: reason = "already_boosted"
	elif state.inventory[id].power_charge <= 0: reason = "no_power_charge"
	if not reason.is_empty(): return {"accepted":false,"reason":reason,"state":state,"events":[],"completed":state.completed,"is_push":false,"key_action":false}
	var next: Dictionary = state.duplicate(true)
	next.inventory[id].power_charge -= 1
	next.power_boost[id] = true
	next.action_count += 1
	next.item_use_count += 1
	return {"accepted":true,"reason":"","state":next,"events":[{"type":"power_activated","id":id}],"completed":next.completed,"is_push":false,"key_action":true}
static func collect(definition: Dictionary, before: Dictionary, state: Dictionary, events: Array) -> void:
	if not definition.required_features.has("power_resources"): return
	for actor: Dictionary in definition.actors:
		if before.actors[actor.id] == state.actors[actor.id]: continue
		for pickup: Dictionary in definition.pickups:
			if pickup.map_id != actor.map_id or state.collected_pickups.has(pickup.id) or Space.from_array(pickup.position) != state.actors[actor.id]: continue
			state.inventory[actor.id][pickup.item] += int(pickup.amount)
			state.collected_pickups.append(pickup.id)
			state.collected_pickups.sort()
			events.append({"type":"pickup_collected","id":pickup.id,"item":pickup.item,"amount":pickup.amount})
