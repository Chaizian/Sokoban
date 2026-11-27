class_name LegacyLevelAdapter
extends RefCounted

# M1仅接受统一协议的基础能力子集，不能把未实现能力静默降级。
const ROOT_KEYS: Array[String] = ["schema_version", "ruleset", "rules_version", "id", "revision", "title", "required_features", "root_map_id", "maps", "actors", "active_actor_id", "boxes", "goals", "features", "gates", "pickups", "containers", "initial_inventory", "metadata", "generation", "witness"]
const REQUIRED_KEYS: Array[String] = ["schema_version", "ruleset", "rules_version", "id", "revision", "title", "required_features", "root_map_id", "maps", "actors", "active_actor_id", "boxes", "goals", "features", "gates", "pickups", "containers", "initial_inventory"]
const MAX_BYTES: int = 1024 * 1024

static func load_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _result({}, ["无法打开关卡文件：%s" % path])
	if file.get_length() > MAX_BYTES:
		return _result({}, ["关卡文件超过1MiB"])
	return parse_text(file.get_as_text())

static func parse_text(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return _result({}, ["关卡文件超过1MiB"])
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return _result({}, ["JSON第%d行：%s" % [parser.get_error_line(), parser.get_error_message()]])
	if not parser.data is Dictionary:
		return _result({}, ["关卡顶层必须是对象"])
	return validate(parser.data)

static func validate(data: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	_keys(data, ROOT_KEYS, REQUIRED_KEYS, "level", errors)
	if not _int_range(data.get("schema_version"), 2, 2) or data.get("ruleset") != "sokoban" or not _int_range(data.get("rules_version"), 1, 1):
		errors.append("不支持的关卡协议或规则版本")
	if not _id(data.get("id")) or not _int_range(data.get("revision"), 1, 2147483647):
		errors.append("关卡id或revision无效")
	if not data.get("title") is String or str(data.get("title", "")).strip_edges().length() not in range(1, 41):
		errors.append("标题长度必须为1～40")
	for field: String in ["required_features", "maps", "actors", "boxes", "goals", "features", "gates", "pickups", "containers"]:
		if not data.get(field) is Array:
			errors.append(field + "必须是数组")
	if not errors.is_empty():
		return _result({}, errors)
	for field: String in ["required_features", "features", "gates", "pickups", "containers"]:
		if not data[field].is_empty():
			errors.append("M1暂不支持能力配置：" + field)
	if data.maps.size() != 1 or data.actors.size() != 1:
		errors.append("M1暂只支持单图单角色")
	if data.boxes.is_empty() or data.boxes.size() > 12 or data.goals.size() != data.boxes.size():
		errors.append("箱子数量须为1～12且与目标相等")
	if not errors.is_empty():
		return _result({}, errors)
	if not data.maps[0] is Dictionary:
		return _result({}, ["maps[0]必须为对象"])
	var map: Dictionary = data.maps[0]
	_keys(map, ["id", "width", "height", "terrain"], ["id", "width", "height", "terrain"], "map", errors)
	if not _id(map.get("id")) or data.root_map_id != map.get("id"):
		errors.append("根地图引用无效")
	if not _int_range(map.get("width"), 4, 24) or not _int_range(map.get("height"), 4, 24):
		errors.append("地图尺寸必须为4～24整数")
	if not map.get("terrain") is Array:
		errors.append("terrain必须为行数组")
	if not errors.is_empty():
		return _result({}, errors)
	var width: int = int(map.width)
	var height: int = int(map.height)
	if map.terrain.size() != height:
		return _result({}, ["terrain行数不符"])
	for y: int in range(height):
		if not map.terrain[y] is String or map.terrain[y].length() != width:
			errors.append("地图第%d行长度错误" % y)
			continue
		var row: String = map.terrain[y]
		for x: int in range(width):
			if row[x] not in ["#", "."]:
				errors.append("M1不支持地形(%d,%d)" % [x, y])
			if (x == 0 or y == 0 or x == width - 1 or y == height - 1) and row[x] != "#":
				errors.append("地图边框必须是固定墙")
	if not errors.is_empty():
		return _result({}, errors)
	var ids: Dictionary = {map.id: true}
	var occupied: Dictionary = {}
	var goal_cells: Dictionary = {}
	for group: String in ["actors", "boxes", "goals"]:
		for raw: Variant in data[group]:
			if not raw is Dictionary:
				errors.append(group + "元素必须为对象")
				continue
			var entity: Dictionary = raw
			var fields: Array[String] = ["id", "map_id", "position"]
			if group == "actors":
				fields.append_array(["base_strength", "abilities"])
			elif group == "boxes":
				fields.append_array(["tag", "weight", "handles"])
			else:
				fields.append("accept_tag")
			_keys(entity, fields, fields, group, errors)
			if not _id(entity.get("id")) or ids.has(entity.get("id")):
				errors.append(group + "实体id无效或重复")
			else:
				ids[entity.id] = true
			if entity.get("map_id") != map.id or not _coordinate(entity.get("position"), width, height):
				errors.append(group + "地图或坐标无效")
				continue
			var position := Vector2i(int(entity.position[0]), int(entity.position[1]))
			if map.terrain[position.y][position.x] == "#":
				errors.append(group + "不能位于墙内")
			if group == "goals":
				if goal_cells.has(position):
					errors.append("目标重叠")
				goal_cells[position] = true
				if entity.get("accept_tag") != "neutral":
					errors.append("M1暂不支持属性目标")
			else:
				if occupied.has(position):
					errors.append("角色/箱子重叠")
				occupied[position] = true
			if group == "actors":
				if not _int_range(entity.get("base_strength"), 1, 1) or not entity.get("abilities") is Array or not entity.get("abilities", []).is_empty():
					errors.append("M1暂不支持角色特殊能力")
			if group == "boxes":
				if entity.get("tag") != "neutral" or not _int_range(entity.get("weight"), 1, 1) or not entity.get("handles") is Array or not entity.get("handles", []).is_empty():
					errors.append("M1暂不支持箱子特殊属性")
	if not errors.is_empty():
		return _result({}, errors)
	var actor_id: String = data.actors[0].id
	if data.active_actor_id != actor_id:
		errors.append("活动角色引用无效")
	var inventory: Variant = data.initial_inventory
	if not inventory is Dictionary or inventory.keys() != [actor_id] or not inventory.get(actor_id) is Dictionary:
		errors.append("初始库存结构无效")
	else:
		var items: Dictionary = inventory[actor_id]
		_keys(items, ["wall_bomb", "power_charge"], ["wall_bomb", "power_charge"], "inventory", errors)
		if not _int_range(items.get("wall_bomb"), 0, 0) or not _int_range(items.get("power_charge"), 0, 0):
			errors.append("M1暂不支持关内道具")
	var all_matched: bool = true
	for box: Dictionary in data.boxes:
		if not goal_cells.has(Vector2i(int(box.position[0]), int(box.position[1]))):
			all_matched = false
	if all_matched:
		errors.append("关卡不能初始已经完成")
	return _result(data.duplicate(true), errors)

static func _keys(data: Dictionary, allowed: Array[String], required: Array[String], context: String, errors: Array[String]) -> void:
	for key: Variant in data.keys():
		if key not in allowed:
			errors.append("%s未知字段：%s" % [context, str(key)])
	for key: String in required:
		if not data.has(key):
			errors.append("%s缺少字段：%s" % [context, key])

static func _int_range(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float):
		return false
	var number: float = float(value)
	return is_finite(number) and number == floor(number) and number >= minimum and number <= maximum

static func _coordinate(value: Variant, width: int, height: int) -> bool:
	return value is Array and value.size() == 2 and _int_range(value[0], 0, width - 1) and _int_range(value[1], 0, height - 1)

static func _id(value: Variant) -> bool:
	if not value is String:
		return false
	var regex := RegEx.new()
	regex.compile("^[a-z0-9_-]{1,64}$")
	return regex.search(value) != null

static func _result(definition: Dictionary, errors: Array[String]) -> Dictionary:
	return {"ok": errors.is_empty(), "definition": definition if errors.is_empty() else {}, "errors": errors}
