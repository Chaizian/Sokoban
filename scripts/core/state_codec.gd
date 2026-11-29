class_name StateCodec
extends RefCounted
## 规则数据规范编码；不包含渲染节点、缓存或动画。
const VOXEL_RULES: Dictionary = {"air": {"solid": false}, "stone": {"solid": true}, "wall": {"solid": true}}

static func content_hash(definition: Dictionary) -> String:
	var data: Dictionary = definition.duplicate(true)
	for key: String in ["id", "revision", "title", "metadata", "generation", "witness"]:
		data.erase(key)
	data["voxel_rules"] = VOXEL_RULES
	if definition.required_features.has("voxel_height"):
		data["actor_surface_rules"] = {"wall_top_walkable": false, "wall_climbable": false, "revision": 1}
	if definition.required_features.has("voxel_collapse"):
		data["voxel_rules"] = VOXEL_RULES.duplicate(true)
		data.voxel_rules["breakable"] = {"solid": true, "fixed": true, "destructible": true}
		data["collapse_rules"] = {"wall_bomb": {"center": "adjacent_breakable", "radius": 1, "same_height": true, "cost": 1, "damage": false}, "gravity": "boxes_and_actors", "fixed_terrain_falls": false}
	if definition.required_features.has("falling_rocks"):
		data["falling_rock_rules"] = {"gravity": "actors_boxes_rocks_bottom_up", "pushable": false, "destructible": false, "supports_boxes_and_rocks": true, "crush_actor": true}
	if definition.required_features.has("hazard_jets"):
		data["hazard_jet_rules"] = {"ray": "same_height_cardinal", "blockers": "fixed_breakable_rocks_boxes_excluded", "actors_block": false, "settlement": "gravity_then_hazard_then_victory", "nozzle_support": false}
	if definition.required_features.has("spring_walls"):
		data["spring_rules"] = {"revision": 1, "cargo": "single_box", "flight": "exact_range_then_gravity", "blocked": "reject_full_transaction", "trigger": "adjacent_actor"}
	if definition.required_features.has("ice_floors"):
		data["ice_rules"] = {"revision": 1, "motion": "cardinal_until_nonice_or_obstacle", "order": "boxes_then_actors", "gap": "enter_then_gravity", "additional_push": false}
	if definition.required_features.has("portal_tiles"):
		data["portal_rules"] = {"revision": 1, "trigger": "final_entered_cell", "max_transits_per_command": 1, "blocked_exit": "reject_transaction", "order": "boxes_then_actors"}
	if definition.required_features.has("glue_boxes"):
		data["glue_rules"] = {"revision": 1, "bond": "same_height_cardinal", "anchor": "fixed_single_box", "mass": "sum_members", "gravity": "rigid_any_support", "release": "whole_group", "group_ice_portal": "reject_transport_landing"}
	if definition.required_features.has("glue_boxes") and (definition.required_features.has("ice_floors") or definition.required_features.has("portal_tiles")):
		data.glue_rules.group_ice_portal = "rigid_group_resolution"
		data["group_surface_rules"] = {"revision": 1, "ice": "all_members_icy_supported", "portal": "one_rigid_offset_all_destinations_free"}
	if definition.get("features", []).any(func(f: Dictionary) -> bool: return f.get("kind") == "glue" and int(f.get("turns", 0)) > 0):
		data["timed_glue_rules"] = {"revision": 1, "clock": "accepted_commands", "new_groups_tick": false, "expires": "before_gravity"}
	if definition.required_features.has("impact_breaking"):
		data["impact_rules"] = {"revision": 1, "breakable": "spring_contact_or_box_rock_fall_at_least_one", "flight_failure": "rollback_all", "actors_break": false, "fixed_terrain": "never"}
	if definition.required_features.has("water_elements"):
		data["voxel_rules"] = data.voxel_rules.duplicate(true)
		data.voxel_rules["lava"] = {"solid": true, "supports": true, "dangerous_top": true}
		data["water_rules"] = {"revision": 1, "contact": "six_faces", "product": "stone", "source_consumed": false, "spread": false, "order": "surfaces_timer_cool_gravity_cool_lava", "initial_cooling": false}
	if definition.required_features.has("fire_elements"):
		data["voxel_rules"] = data.voxel_rules.duplicate(true)
		data.voxel_rules["frost"] = {"solid": true, "supports": true, "destructible": false}
		data["fire_rules"] = {"revision": 1, "contact": "six_faces", "product": "air", "source_consumed": false, "spread": false, "initial_reaction": false, "order": "react_gravity_until_stable", "max_rounds": 4096}
	if definition.required_features.has("ice_elements"):
		data["voxel_rules"] = data.voxel_rules.duplicate(true)
		data.voxel_rules["pond"] = {"solid": true, "supports": true, "dangerous_top": true}
		data.voxel_rules["glacier"] = {"solid": true, "supports": true, "sliding_top": true}
		data["freeze_rules"] = {"revision": 1, "contact": "six_faces", "source_consumed": false, "initial_reaction": false, "conflict": "cancel_thermal_target", "order": "motion_react_gravity_stable", "max_rounds": 4096}
	if definition.required_features.has("magnetic_tools"):
		data["magnet_rules"] = {"revision": 1, "range": 3, "target": "nearest_entity_metal_only", "motion": "single_cell_then_public_resolution"}
	if definition.required_features.has("weighted_boxes"):
		data["weighted_box_rules"] = {"revision": 1, "weight": [1, 2], "base_strength": [1, 2], "hand_push": "single_unglued_weight_le_strength", "group_hand_push": "requires_transport", "spring_mass": "sum_members", "magnet_strength": "independent", "automatic_climb": false}
	if definition.required_features.has("tagged_goals"):
		data["tagged_goal_rules"] = {"revision": 1, "tags": ["neutral", "circle", "triangle", "square"], "matching": "exact", "neutral_wildcard": false, "wrong_box": "passable"}
	if definition.required_features.has("power_resources"):
		data["power_resource_rules"] = {"revision": 1, "charge_cost": 1, "consume": "successful_heavy_push", "pickup": "final_actor_landing", "capacity": 9}
	if definition.required_features.has("contextual_climbing"):
		data["ladders"] = definition.ladders.duplicate(true)
		data["contextual_climbing_rules"] = {"revision": 1, "box": "fixed_terrain_behind_only", "wall": "ladder_face_and_top", "explicit_climb": false}
	if definition.required_features.has("automatic_mechanisms"):
		data["automatic_rules"] = {"revision":1,"budget":256,"glue":"clockwise_double_slots","magnet":"supported_continuous_conflict_cancel","actor_field":"transparent_occupied_cell_blocks_cargo","safety":"transaction_reject"}
	return canonical(data).sha256_text()

static func canonical(value: Variant) -> String:
	if value is Vector3i:
		return canonical([value.x, value.y, value.z])
	if value is Vector2i:
		return canonical([value.x, value.y])
	if value is Dictionary:
		# 覆盖表使用三维格作键，转成有序记录，避免String(Vector3i)依赖。
		if not value.is_empty() and value.keys()[0] is Vector3i:
			var cells: Array = []
			for cell: Vector3i in value:
				cells.append({"position": [cell.x, cell.y, cell.z], "kind": value[cell]})
			return canonical(cells)
		var keys: Array = value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		var parts: PackedStringArray = []
		for key: Variant in keys:
			parts.append(JSON.stringify(str(key)) + ":" + canonical(value[key]))
		return "{" + ",".join(parts) + "}"
	if value is Array:
		var items: Array = value.duplicate()
		if not items.is_empty() and items[0] is Dictionary:
			if items[0].has("id"):
				items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
			elif items[0].has("position"):
				items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					for axis: int in [2, 1, 0]:
						if a.position[axis] != b.position[axis]: return a.position[axis] < b.position[axis]
					return false)
		var parts: PackedStringArray = []
		for item: Variant in items:
			parts.append(canonical(item))
		return "[" + ",".join(parts) + "]"
	if value is float and value == floor(value):
		return str(int(value))
	return JSON.stringify(value)

static func fingerprint(state: Dictionary) -> String:
	return canonical(state).sha256_text()
