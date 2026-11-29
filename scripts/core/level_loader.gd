class_name LevelLoader
extends RefCounted
## 唯一运行模型为schema3；schema2先严格校验再单向导入。
const Hazard = preload("res://scripts/core/hazard_field.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Legacy = preload("res://scripts/core/legacy_level_adapter.gd")
const Goals = preload("res://scripts/core/goal_rules.gd")
const Space = preload("res://scripts/core/cell_space.gd")
const ROOT_KEYS: Array[String] = ["schema_version", "ruleset", "rules_version", "id", "revision", "title", "required_features", "root_map_id", "maps", "actors", "active_actor_id", "boxes", "goals", "features", "gates", "pickups", "containers", "initial_inventory", "metadata", "generation", "witness"]
const REQUIRED_KEYS: Array[String] = ["schema_version", "ruleset", "rules_version", "id", "revision", "title", "required_features", "root_map_id", "maps", "actors", "active_actor_id", "boxes", "goals", "features", "gates", "pickups", "containers", "initial_inventory"]
const MAX_BYTES: int = 1024 * 1024

static func load_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _result({}, ["无法打开关卡文件：" + path])
	if file.get_length() > MAX_BYTES:
		return _result({}, ["关卡文件超过1MiB"])
	return parse_text(file.get_as_text())

static func parse_text(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return _result({}, ["关卡文件超过1MiB"])
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary:
		return _result({}, ["关卡JSON无效"])
	return validate(parser.data)

static func validate(data: Dictionary) -> Dictionary:
	if data.get("schema_version") == 2:
		var checked: Dictionary = Legacy.validate(data)
		if not checked.ok:
			return checked
		return _validate_voxel(import_schema2(checked.definition))
	return _validate_voxel(data)

static func import_schema2(data: Dictionary) -> Dictionary:
	var next: Dictionary = data.duplicate(true)
	next.schema_version = 3
	next.rules_version = 2
	next.required_features = ["voxel_grid"]
	next.erase("witness")
	# 旧见证hash不能沿用；原始文件不写回。
	for group: String in ["actors", "boxes", "goals"]:
		for entity: Dictionary in next[group]:
			entity.position = [entity.position[0], entity.position[1], 0]
	var maps: Array = []
	for old_map: Dictionary in data.maps:
		var voxels: Array = []
		for y: int in range(int(old_map.height)):
			for x: int in range(int(old_map.width)):
				voxels.append({"position": [x, y, -1], "kind": "stone"})
				if old_map.terrain[y][x] == "#":
					voxels.append({"position": [x, y, 0], "kind": "wall"})
					voxels.append({"position": [x, y, 1], "kind": "wall"})
		maps.append({"id": old_map.id, "bounds": {"width": old_map.width, "depth": old_map.height, "min_h": -1, "height": 6}, "voxels": voxels})
	next.maps = maps
	return next

static func _validate_voxel(data: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var capabilities: Array = data.required_features.duplicate() if data.get("required_features") is Array else []
	var automatic: bool = capabilities.has("automatic_mechanisms")
	if automatic and capabilities[-1] == "automatic_mechanisms": capabilities.pop_back()
	var explicit: bool = capabilities.has("explicit_controls")
	if explicit and capabilities[-1] == "explicit_controls": capabilities.pop_back()
	var contextual: bool = capabilities.has("contextual_climbing")
	if contextual and capabilities[-1] == "contextual_climbing": capabilities.pop_back()
	var power: bool = capabilities.has("power_resources")
	if power and capabilities[-1] == "power_resources": capabilities.pop_back()
	var tagged: bool = capabilities.has("tagged_goals")
	if tagged and capabilities[-1] == "tagged_goals": capabilities.pop_back()
	var weighted: bool = capabilities.has("weighted_boxes")
	if weighted and capabilities[-1] == "weighted_boxes": capabilities.pop_back()
	var magnetic: bool = capabilities.has("magnetic_tools")
	if magnetic and capabilities[-1] == "magnetic_tools": capabilities.pop_back()
	var freeze: bool = capabilities.has("ice_elements")
	if freeze and capabilities[-1] == "ice_elements": capabilities.pop_back()
	var fire: bool = capabilities.has("fire_elements")
	if fire and capabilities[-1] == "fire_elements": capabilities.pop_back()
	var water: bool = capabilities.has("water_elements")
	if water and capabilities[-1] == "water_elements": capabilities.pop_back()
	var impact: bool = capabilities.has("impact_breaking")
	if impact and capabilities[-1] == "impact_breaking": capabilities.pop_back()
	var glue: bool = capabilities.has("glue_boxes")
	if glue and capabilities[-1] == "glue_boxes": capabilities.pop_back()
	var portals: bool = capabilities.has("portal_tiles")
	if portals and capabilities[-1] == "portal_tiles": capabilities.pop_back()
	var ice: bool = capabilities.has("ice_floors")
	if ice and capabilities[-1] == "ice_floors": capabilities.pop_back()
	var springs: bool = capabilities.has("spring_walls")
	if springs and capabilities[-1] == "spring_walls": capabilities.pop_back()
	var jets: bool = capabilities == ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "hazard_jets"]
	var falling: bool = jets or capabilities == ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks"]
	_keys(data, ROOT_KEYS + (["stations"] if explicit or automatic else []) + (["ladders"] if contextual else []) + (["rocks"] if falling else []) + (["hazards"] if jets else []), REQUIRED_KEYS + (["stations"] if explicit or automatic else []) + (["ladders"] if contextual else []) + (["rocks"] if falling else []) + (["hazards"] if jets else []), "level", errors)
	if jets and (not data.get("hazards") is Array or data.get("hazards", []).size() < 1 or data.get("hazards", []).size() > 16):
		errors.append("hazards必须为1～16个喷口的数组")
	if falling and (not data.get("rocks") is Array or data.get("rocks", []).size() < 1 or data.get("rocks", []).size() > 64):
		errors.append("rocks必须为1～64个石块的数组")
	if not _int_range(data.get("schema_version"), 3, 3) or data.get("ruleset") != "sokoban" or not _int_range(data.get("rules_version"), 2, 2):
		errors.append("不支持的关卡协议或规则版本")
	if not _id(data.get("id")) or not _int_range(data.get("revision"), 1, 2147483647):
		errors.append("关卡id或revision无效")
	if not data.get("title") is String or str(data.get("title", "")).strip_edges().length() not in range(1, 41):
		errors.append("标题长度必须为1～40")
	for field: String in ["required_features", "maps", "actors", "boxes", "goals", "features", "gates", "pickups", "containers"]:
		if not data.get(field) is Array:
			errors.append(field + "必须为数组")
	if not errors.is_empty():
		return _result({}, errors)
	if capabilities != ["voxel_grid"] and capabilities != ["voxel_grid", "voxel_height"] and capabilities != ["voxel_grid", "voxel_height", "voxel_collapse"] and not falling:
		errors.append("当前支持voxel_grid、voxel_height及voxel_collapse的精确能力组合")
	if automatic and (explicit or not contextual): errors.append("automatic_mechanisms需要contextual_climbing并与explicit_controls互斥")
	if explicit and not contextual: errors.append("explicit_controls需要contextual_climbing")
	if contextual and not capabilities.has("voxel_height"): errors.append("梯面需要高度能力")
	if springs and (not capabilities.has("voxel_height") or data.features.size() < 1 or data.features.size() > 304):
		errors.append("弹簧需要高度能力和1～16个features")
	if (water or fire or freeze or magnetic) and not capabilities.has("voxel_height"):
		errors.append("水元素需要高度能力")
	if impact and not capabilities.has("voxel_collapse"):
		errors.append("撞击破坏需要voxel_collapse能力")
	if glue and not capabilities.has("voxel_height"):
		errors.append("粘胶需要高度能力")
	if portals and not capabilities.has("voxel_height"):
		errors.append("传送需要高度能力")
	if ice and not capabilities.has("voxel_height"):
		errors.append("冰面需要高度能力")
	for field: String in (["gates", "pickups", "containers"] if springs or ice or portals or glue or magnetic else ["features", "gates", "pickups", "containers"]):
		if not data[field].is_empty() and not (field == "pickups" and power):
			errors.append("当前尚不支持：" + field)
	if data.maps.size() != 1 or data.actors.size() != 1:
		errors.append("本演示只支持单图单角色")
	if data.boxes.is_empty() or data.boxes.size() > 12 or data.goals.size() != data.boxes.size():
		errors.append("须有1～12箱，且箱目标数量相等")
	if not errors.is_empty():
		return _result({}, errors)
	if not data.maps[0] is Dictionary:
		return _result({}, ["地图必须为对象"])
	var map: Dictionary = data.maps[0]
	_keys(map, ["id", "bounds", "voxels"], ["id", "bounds", "voxels"], "map", errors)
	if not _id(map.get("id")) or data.root_map_id != map.get("id"):
		errors.append("根地图引用无效")
	if not map.get("bounds") is Dictionary or not map.get("voxels") is Array:
		errors.append("地图bounds/voxels无效")
	if not errors.is_empty():
		return _result({}, errors)
	var bounds: Dictionary = map.bounds
	_keys(bounds, ["width", "depth", "min_h", "height"], ["width", "depth", "min_h", "height"], "bounds", errors)
	if not _int_range(bounds.get("width"), 4, 24) or not _int_range(bounds.get("depth"), 4, 24) or not _int_range(bounds.get("height"), 4, 12) or not _int_range(bounds.get("min_h"), -12, 0):
		errors.append("体素地图尺寸/高度范围无效")
	if map.voxels.size() > 24 * 24 * 12:
		errors.append("体素数量超限")
	if not errors.is_empty():
		return _result({}, errors)
	var collapse: bool = data.required_features.has("voxel_collapse")
	var solid: Dictionary = {}
	for raw: Variant in map.voxels:
		if not raw is Dictionary:
			errors.append("voxel必须为对象")
			continue
		_keys(raw, ["position", "kind"], ["position", "kind"], "voxel", errors)
		if not _coordinate(raw.get("position"), bounds) or raw.get("kind") not in ((["stone", "wall", "breakable"] if collapse else ["stone", "wall"]) + (["lava"] if water else []) + (["frost"] if fire else []) + (["pond", "glacier"] if freeze else [])):
			errors.append("体素坐标或种类无效")
			continue
		var position: Vector3i = Space.from_array(raw.position)
		if raw.kind == "breakable" and (position.x == 0 or position.y == 0 or position.x == int(bounds.width) - 1 or position.y == int(bounds.depth) - 1):
			errors.append("边框不能使用可破坏体素")
		if solid.has(position):
			errors.append("体素重复占位：" + str(position))
		solid[position] = raw.kind
	if not errors.is_empty():
		return _result({}, errors)
	var ids: Dictionary = {map.id: true}
	var occupied: Dictionary = {}
	var box_cells: Dictionary = {}
	var goal_cells: Dictionary = {}
	var rock_cells: Dictionary = {}
	for group: String in (["rocks", "actors", "boxes", "goals"] if falling else ["actors", "boxes", "goals"]):
		for raw: Variant in data[group]:
			if not raw is Dictionary:
				errors.append(group + "元素必须为对象")
				continue
			var fields: Array[String] = ["id", "map_id", "position"]
			if group == "actors": fields.append_array(["base_strength", "abilities"])
			elif group == "boxes": fields.append_array(["tag", "weight", "handles"])
			elif group == "goals": fields.append("accept_tag")
			_keys(raw, fields + (["material"] if magnetic and group == "boxes" else []) + (["element"] if (water or fire or freeze) and group == "boxes" else []), fields, group, errors)
			if group == "boxes" and raw.get("element", "none") not in (["none"] + (["water"] if water else []) + (["fire"] if fire else []) + (["ice"] if freeze else [])):
				errors.append("箱元素须为none或water")
			if not _id(raw.get("id")) or ids.has(raw.get("id")):
				errors.append("实体ID重复或无效")
			else:
				ids[raw.id] = true
			if raw.get("map_id") != map.id or not _coordinate(raw.get("position"), bounds):
				errors.append("实体地图/坐标无效")
				continue
			var position: Vector3i = Space.from_array(raw.position)
			if solid.has(position):
				errors.append("实体与实心体素重叠")
			if group == "goals":
				if goal_cells.has(position): errors.append("目标重叠")
				goal_cells[position] = true
				if not raw.get("accept_tag") is String or raw.get("accept_tag") not in (Goals.TAGS if tagged else ["neutral"]): errors.append("目标标签无效或缺少tagged_goals能力：" + str(raw.get("id")))
				if not solid.has(position - Space.UP_HEIGHT) and not rock_cells.has(position - Space.UP_HEIGHT): errors.append("目标必须位于固定支撑面上")
			else:
				if occupied.has(position): errors.append("角色/箱子重叠")
				occupied[position] = true
			if group == "rocks":
				rock_cells[position] = true
			if group == "actors":
				if not _int_range(raw.get("base_strength"), 1, 2 if weighted else 1) or not raw.get("abilities") is Array or raw.get("abilities", []) not in ([[], ["power_push"]] if power else [[]]):
					errors.append("角色基础力量须为1/2（2需要weighted_boxes能力），abilities须为空")
			if group == "boxes":
				box_cells[position] = true
				if raw.has("material") and raw.material not in ["wood", "metal"]: errors.append("箱材质无效")
				if not raw.get("tag") is String or raw.get("tag") not in (Goals.TAGS if tagged else ["neutral"]): errors.append("箱标签无效或缺少tagged_goals能力：" + str(raw.get("id")))
				if not _int_range(raw.get("weight"), 1, 2 if weighted else 1) or not raw.get("handles") is Array or not raw.get("handles", []).is_empty():
					errors.append("箱重量须为1/2（2需要weighted_boxes能力），handles须为空")
	if not errors.is_empty():
		return _result({}, errors)
	var nozzles: Dictionary = {}
	if jets:
		for raw: Variant in data.hazards:
			if not raw is Dictionary:
				errors.append("hazard必须为对象")
				continue
			_keys(raw, ["id", "map_id", "position", "direction", "range"], ["id", "map_id", "position", "direction", "range"], "hazard", errors)
			if not _id(raw.get("id")) or ids.has(raw.get("id")):
				errors.append("喷口ID重复或无效")
			else:
				ids[raw.id] = true
			if raw.get("direction") not in ["U", "D", "L", "R"] or not _int_range(raw.get("range"), 1, 24):
				errors.append("喷口方向或射程无效")
			if raw.get("map_id") != map.id or not _coordinate(raw.get("position"), bounds):
				errors.append("喷口地图/坐标无效")
				continue
			var position: Vector3i = Space.from_array(raw.position)
			if solid.get(position, "air") not in ["wall", "stone"]:
				errors.append("喷口须锚定固定wall/stone体素")
			nozzles[position] = true
	if not errors.is_empty():
		return _result({}, errors)
	if springs or ice or portals or glue or magnetic:
		var feature_cells: Dictionary = {}
		var spring_count: int = 0
		var ice_count: int = 0
		var portal_count: int = 0
		var glue_count: int = 0
		var magnet_count: int = 0
		var pairs: Dictionary = {}
		for raw: Variant in data.features:
			if not raw is Dictionary:
				errors.append("feature必须为对象")
				continue
			if not raw.get("kind") is String:
				errors.append("机关kind须为字符串")
				continue
			var is_ice: bool = raw.get("kind") == "ice"
			var is_portal: bool = raw.get("kind") == "portal"
			var is_magnet: bool = raw.get("kind") == "magnet"
			var is_glue: bool = raw.get("kind") == "glue"
			var fields: Array = ["id", "kind", "map_id", "position"]
			if is_glue or is_magnet:
				if not raw.get("mode") is String: errors.append("机关mode须为字符串"); continue
				fields.append_array(["direction", "mode"])
			elif is_portal: fields.append("pair_id")
			elif not is_ice: fields.append_array(["direction", "range", "capacity"])
			_keys(raw, fields + (["range"] if automatic and is_magnet else []) + (["turns"] if is_glue else []), fields, "feature", errors)
			if (is_ice and not ice) or (is_portal and not portals) or (is_glue and not glue) or (is_magnet and not magnetic) or (not is_magnet and not is_ice and not is_portal and not is_glue and (not springs or raw.get("kind") != "spring")):
				errors.append("机关类型与能力不匹配")
			if not _id(raw.get("id")) or ids.has(raw.get("id")):
				errors.append("机关ID无效/重复")
			else: ids[raw.id] = true
			if is_ice: ice_count += 1
			elif is_magnet:
				magnet_count += 1
				if raw.has("range") and not _int_range(raw.range,1,12): errors.append("磁体射程须1～12整数")
				if raw.get("direction") not in ["U", "D", "L", "R"] or raw.get("mode") not in (["attract"] if automatic else ["attract", "repel"]): errors.append("磁体方向或模式无效")
			elif is_glue:
				glue_count += 1
				if raw.has("turns") and not _int_range(raw.turns, 0, 9): errors.append("胶持续回合须为0～9整数")
				if raw.get("direction") not in ["U", "D", "L", "R"] or raw.get("mode") not in (["bond", "split"] if automatic else ["bond", "anchor"]):
					errors.append("粘胶方向或模式无效")
			elif is_portal:
				portal_count += 1
				if not _id(raw.get("pair_id")): errors.append("传送配对ID无效")
				else: pairs[raw.pair_id] = int(pairs.get(raw.pair_id, 0)) + 1
			else:
				spring_count += 1
				if raw.get("direction") not in ["U", "D", "L", "R"] or not _int_range(raw.get("range"), 1, 12) or not _int_range(raw.get("capacity"), 1, 12):
					errors.append("弹簧方向、射程或承载无效")
			if raw.get("map_id") != map.id or not _coordinate(raw.get("position"), bounds):
				errors.append("机关地图/坐标无效")
				continue
			var position: Vector3i = Space.from_array(raw.position)
			if automatic and is_glue and raw.get("direction") in ["U","R","D","L"]:
				if raw.has("turns"): errors.append("自动胶不使用turns")
				for slot: Vector3i in load("res://scripts/core/automatic_rules.gd").slots(raw):
					if not _coordinate([slot.x,slot.y,slot.z],bounds) or solid.has(slot): errors.append("自动胶双槽越界或占实心格")
			if feature_cells.has(position) or nozzles.has(position): errors.append("机关不能重复占位或与喷口重叠")
			feature_cells[position] = true
			if is_ice or is_portal:
				if solid.has(position) or solid.get(position - Space.UP_HEIGHT, "air") not in ["stone", "breakable"]:
					errors.append("地面机关站立格须为空地，下一格须有stone/breakable地板")
			elif solid.get(position, "air") not in ["wall", "stone"]:
				errors.append("弹簧须锚定固定wall/stone")
		if magnetic and (magnet_count < 1 or magnet_count > 16): errors.append("磁体数量须1～16")
		if springs and (spring_count < 1 or spring_count > 16): errors.append("弹簧数量须1～16")
		if ice and (ice_count < 1 or ice_count > 256): errors.append("冰面数量须1～256")
		if glue and (glue_count < 1 or glue_count > 16): errors.append("粘胶机关数量须1～16")
		if portals and (portal_count < 2 or portal_count > 16): errors.append("传送端点数量须2～16")
		for pair: String in pairs:
			if pairs[pair] != 2: errors.append("传送配对须恰好两个端点：" + pair)
	if not errors.is_empty(): return _result({}, errors)
	_validate_ladders(data, ids, errors)
	# 梯面可能来自非法外部JSON；结构未通过时不能再查询墙顶授权。
	if not errors.is_empty(): return _result({}, errors)
	for group: String in (["actors", "boxes", "rocks"] if falling else ["actors", "boxes"]):
		for entity: Dictionary in data[group]:
			var below: Vector3i = Space.from_array(entity.position) - Space.UP_HEIGHT
			if group == "actors" and data.required_features.has("voxel_height") and solid.get(below) == "wall" and not data.get("ladders", []).any(func(l: Dictionary) -> bool: return Space.from_array(l.position) == below):
				errors.append("角色不能出生在墙顶，请使用stone台地")
			if nozzles.has(below) or (not solid.has(below) and not box_cells.has(below) and not rock_cells.has(below)):
				errors.append("初始实体没有支撑：" + str(entity.id))
	var actor_id: String = data.actors[0].id
	if data.active_actor_id != actor_id:
		errors.append("活动角色引用无效")
	var inventory: Variant = data.get("initial_inventory")
	if not inventory is Dictionary or inventory.keys() != [actor_id] or not inventory.get(actor_id) is Dictionary:
		errors.append("初始库存无效")
	else:
		_keys(inventory[actor_id], ["wall_bomb", "power_charge"], ["wall_bomb", "power_charge"], "inventory", errors)
		if not _int_range(inventory[actor_id].get("wall_bomb"), 0, 9 if collapse else 0) or not _int_range(inventory[actor_id].get("power_charge"), 0, 9 if power else 0):
			errors.append("道具尚未实现")
	if power:
		if data.pickups.size() > 18: errors.append("拾取数量超过18")
		var pickup_cells: Dictionary = {}
		var totals: Dictionary = {"wall_bomb": 0, "power_charge": 0}
		for raw: Variant in data.pickups:
			if not raw is Dictionary:
				errors.append("拾取必须为对象")
				continue
			_keys(raw, ["id", "map_id", "position", "item", "amount"], ["id", "map_id", "position", "item", "amount"], "pickup", errors)
			if not _id(raw.get("id")) or ids.has(raw.get("id")): errors.append("拾取ID无效或重复")
			else: ids[raw.id] = true
			if raw.get("item") not in ["power_charge", "wall_bomb"] or not _int_range(raw.get("amount"), 1, 9):
				errors.append("拾取种类/数量无效")
				continue
			if raw.item == "wall_bomb" and not collapse: errors.append("炸弹补给需要坍塌能力")
			totals[raw.item] += int(raw.amount)
			if raw.get("map_id") != map.id or not _coordinate(raw.get("position"), bounds):
				errors.append("拾取地图/坐标无效")
				continue
			var cell: Vector3i = Space.from_array(raw.position)
			if solid.has(cell) or occupied.has(cell) or goal_cells.has(cell) or pickup_cells.has(cell) or not solid.has(cell - Space.UP_HEIGHT): errors.append("拾取占位或支撑无效")
			for feature: Dictionary in data.features:
				if Space.from_array(feature.position) == cell: errors.append("拾取与机关重叠")
			pickup_cells[cell] = true
		if inventory is Dictionary and inventory.get(actor_id) is Dictionary:
			for item: String in totals:
				if _int_range(inventory[actor_id].get(item), 0, 9) and int(inventory[actor_id][item]) + totals[item] > 9: errors.append("库存加拾取总量超过9")
	if errors.is_empty():
		for tag: String in Goals.TAGS:
			var boxes_count: int = 0
			var goals_count: int = 0
			for box: Dictionary in data.boxes:
				if box.tag == tag: boxes_count += 1
			for goal: Dictionary in data.goals:
				if goal.accept_tag == tag: goals_count += 1
			if boxes_count != goals_count: errors.append("标签箱目标数量不等：" + tag)
		if Goals.all_matched(data, Rules.build_initial_state(data)):
			errors.append("关卡不能初始全部完成")
	if data.has("metadata") and not data.metadata is Dictionary:
		errors.append("metadata必须为对象")
	if (water or freeze) and errors.is_empty():
		if not load("res://scripts/core/element_rules.gd").lava_contacts(data, Rules.build_initial_state(data)).is_empty():
			errors.append("角色或箱子初始接触岩浆")
	if jets and errors.is_empty():
		var initial: Dictionary = Rules.build_initial_state(data)
		for actor: Dictionary in data.actors:
			if Hazard.cells(data, initial, actor.map_id).has(initial.actors[actor.id]):
				errors.append("角色初始接触危险喷流")
	_validate_stations(data, ids, errors)
	if automatic and errors.is_empty():
		var initial: Dictionary = load("res://scripts/core/rule_engine.gd").build_initial_state(data)
		if initial.has("initial_error"): errors.append("自动初态无效：" + initial.initial_error)
	return _result(data.duplicate(true), errors)

static func _keys(data: Dictionary, allowed: Array, required: Array, context: String, errors: Array[String]) -> void:
	for key: Variant in data:
		if key not in allowed: errors.append(context + "未知字段：" + str(key))
	for key: String in required:
		if not data.has(key): errors.append(context + "缺少字段：" + key)

static func _int_range(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floor(value) and value >= minimum and value <= maximum

static func _coordinate(value: Variant, bounds: Dictionary) -> bool:
	return value is Array and value.size() == 3 and _int_range(value[0], 0, int(bounds.width) - 1) and _int_range(value[1], 0, int(bounds.depth) - 1) and _int_range(value[2], int(bounds.min_h), int(bounds.min_h) + int(bounds.height) - 1)

static func _id(value: Variant) -> bool:
	if not value is String: return false
	var regex := RegEx.new()
	regex.compile("^[a-z0-9_-]{1,64}$")
	return regex.search(value) != null

static func _result(definition: Dictionary, errors: Array[String]) -> Dictionary:
	return {"ok": errors.is_empty(), "definition": definition if errors.is_empty() else {}, "errors": errors}

static func _validate_ladders(data: Dictionary, ids: Dictionary, errors: Array[String]) -> void:
	if not data.required_features.has("contextual_climbing"):
		if data.has("ladders"): errors.append("ladders需要contextual_climbing")
		return
	if not data.get("ladders") is Array or data.get("ladders", []).size() > 64:
		errors.append("ladders须为最多64项数组")
		return
	var map: Dictionary = data.maps[0]
	var faces: Dictionary = {}
	for raw: Variant in data.ladders:
		if not raw is Dictionary:
			errors.append("梯面须为对象")
			continue
		_keys(raw, ["id", "map_id", "position", "direction"], ["id", "map_id", "position", "direction"], "ladder", errors)
		if not _id(raw.get("id")) or ids.has(raw.get("id")): errors.append("梯面ID无效或重复")
		else: ids[raw.id] = true
		if raw.get("map_id") != map.id or raw.get("direction") not in ["U", "D", "L", "R"] or not _coordinate(raw.get("position"), map.bounds):
			errors.append("梯面坐标或方向无效")
			continue
		var p: Vector3i = Space.from_array(raw.position)
		var top: Vector3i = p + Space.UP_HEIGHT
		if not Space.contains(map.bounds, top) or not Space.contains(map.bounds, p - Space.DIRECTIONS[raw.direction]): errors.append("梯面入口或顶面越界")
		var wall: bool = false
		for voxel: Dictionary in map.voxels:
			if Space.from_array(voxel.position) == p and voxel.kind == "wall": wall = true
			if Space.from_array(voxel.position) == top: errors.append("梯面顶面不空闲")
		for group: String in ["actors", "boxes", "rocks", "hazards", "features", "pickups"]:
			for entity: Dictionary in data.get(group, []):
				if Space.from_array(entity.position) == p: errors.append("梯面与实体或机关重叠")
		if not wall: errors.append("梯面必须附着wall")
		var face: String = str(p) + raw.direction
		if faces.has(face): errors.append("梯面重复")
		faces[face] = true

static func _validate_stations(data: Dictionary, ids: Dictionary, errors: Array[String], draft: bool = false) -> void:
	if not data.required_features.has("explicit_controls") and not data.required_features.has("automatic_mechanisms"):
		if data.has("stations"): errors.append("stations需要explicit_controls")
		return
	if not data.get("stations") is Array or data.get("stations", []).size() > 64:
		errors.append("stations须为0～64项数组")
		return
	var map: Dictionary = data.maps[0]
	var cells: Dictionary = {}
	for raw: Variant in data.stations:
		if not raw is Dictionary:
			errors.append("操作位须为对象")
			continue
		var action: Variant = raw.get("action")
		if not action is String:
			errors.append("操作位action须为字符串")
			continue
		var keys: Array = ["id", "map_id", "position", "action"]
		if not raw.get("action") is String: errors.append("操作action须为字符串"); continue
		if action == "wall_bomb": keys.append("target_position")
		elif action in ["spring", "glue", "magnet"]: keys.append("target_id")
		if data.required_features.has("automatic_mechanisms") and action != "wall_bomb": errors.append("自动关仅允许爆破操作位")
		_keys(raw, keys, keys, "station", errors)
		if not _id(raw.get("id")) or ids.has(raw.get("id")): errors.append("操作位ID无效或重复")
		else: ids[raw.id] = true
		if action not in ["spring", "glue", "magnet", "wall_bomb", "power_push"] or raw.get("map_id") != map.id or not _coordinate(raw.get("position"), map.bounds):
			errors.append("操作位动作、地图或坐标无效")
			continue
		var p: Vector3i = Space.from_array(raw.position)
		if cells.has(p): errors.append("操作位格重复")
		cells[p] = true
		var supported: bool = false
		for voxel: Dictionary in map.voxels:
			if Space.from_array(voxel.position) == p: errors.append("操作位不能位于实心体素")
			if Space.from_array(voxel.position) == p - Space.UP_HEIGHT:
				supported = true
				if voxel.kind in ["lava", "pond"]: errors.append("操作位支撑表面危险")
				if voxel.kind == "wall" and not data.get("ladders", []).any(func(l: Dictionary) -> bool: return Space.from_array(l.position) == p - Space.UP_HEIGHT): errors.append("操作位墙顶缺少梯面")
		for hazard: Dictionary in data.get("hazards", []):
			if Space.from_array(hazard.position) == p: errors.append("操作位不能与喷口重叠")
		if not supported and not draft: errors.append("操作位缺少固定支撑")
		if action == "power_push":
			if not data.required_features.has("power_resources"): errors.append("强化操作位需要power_resources")
			continue
		var target: Variant = null
		if action == "wall_bomb":
			if not data.required_features.has("voxel_collapse"): errors.append("爆破操作位需要voxel_collapse")
			if _coordinate(raw.get("target_position"), map.bounds):
				for voxel: Dictionary in map.voxels:
					if Space.from_array(voxel.position) == Space.from_array(raw.target_position) and voxel.kind == "breakable": target = Space.from_array(voxel.position)
		else:
			if not _id(raw.get("target_id")): errors.append("操作位目标ID无效")
			for feature: Dictionary in data.features:
				if feature.id == raw.get("target_id") and feature.kind == action: target = Space.from_array(feature.position)
		if target == null:
			if not draft: errors.append("操作位目标不存在或类型不匹配")
		elif target.z != p.z or absi(target.x-p.x)+absi(target.y-p.y) != 1: errors.append("操作位目标须同高相邻")
