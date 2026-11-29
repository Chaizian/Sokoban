class_name EditorDocument
extends RefCounted
## 编辑命令拥有草稿；公开读取与导出均隔离引用，不依赖UI或文件系统。
const Loader = preload("res://scripts/core/level_loader.gd")
const TAGS: Array[String] = ["neutral", "circle", "triangle", "square"]
const HISTORY_CAP: int = 256
var definition: Dictionary:
	get: return _definition.duplicate(true)
var _definition: Dictionary = {}
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
var _saved: Dictionary = {}
var _stroke_active: bool = false
var _stroke_before: Dictionary = {}
static var _last_id: int = 0

func new_level(width: int = 9, depth: int = 7, enable_contextual: bool = true, enable_explicit: bool = true, enable_auto: bool = true) -> void:
	width = clampi(width, 4, 24)
	depth = clampi(depth, 4, 24)
	_last_id = maxi(_last_id + 1, Time.get_ticks_usec())
	var voxels: Array = []
	for y: int in range(depth):
		for x: int in range(width):
			voxels.append({"position": [x, y, -1], "kind": "stone"})
			if x == 0 or y == 0 or x == width - 1 or y == depth - 1:
				for h: int in range(2): voxels.append({"position": [x, y, h], "kind": "wall"})
	_definition = {"schema_version": 3, "ruleset": "sokoban", "rules_version": 2,
		"id": "custom_%d_%d" % [int(Time.get_unix_time_from_system()), _last_id], "revision": 1, "title": "新关卡",
		"required_features": ["voxel_grid", "voxel_height"], "root_map_id": "main",
		"maps": [{"id": "main", "bounds": {"width": width, "depth": depth, "min_h": -1, "height": 6}, "voxels": voxels}],
		"actors": [{"id": "actor_1", "map_id": "main", "position": [1, 1, 0], "base_strength": 1, "abilities": []}],
		"active_actor_id": "actor_1",
		"boxes": [{"id": "box_1", "map_id": "main", "position": [mini(3, width - 2), 2 if depth > 4 or width > 4 else 1, 0], "tag": "neutral", "weight": 1, "handles": []}],
		"goals": [{"id": "goal_1", "map_id": "main", "position": [width - 2, depth - 2, 0], "accept_tag": "neutral"}],
		"features": [], "gates": [], "pickups": [], "containers": [],
		"initial_inventory": {"actor_1": {"wall_bomb": 0, "power_charge": 0}}}
	if enable_contextual:
		_definition.required_features.append("contextual_climbing")
		_definition["ladders"] = []
	if enable_contextual and enable_auto:
		_definition.required_features.append("automatic_mechanisms")
		_definition["stations"] = []
	elif enable_contextual and enable_explicit:
		_definition.required_features.append("explicit_controls")
		_definition["stations"] = []
	# 窄图也不能新建即完成。
	if _definition.boxes[0].position == _definition.goals[0].position:
		_definition.boxes[0].position = [2, 1, 0]
	_stroke_active = false
	_stroke_before = {}
	_undo_stack.clear()
	_redo_stack.clear()
	_saved = {}

func load_definition(data: Dictionary) -> Dictionary:
	var result: Dictionary = Loader.validate(data)
	if not result.ok: return result
	var candidate: Dictionary = result.definition.duplicate(true)
	var bounds: Dictionary = candidate.maps[0].bounds
	if int(bounds.min_h) < -2 or int(bounds.height) > 6 or int(bounds.min_h) + int(bounds.height) > 5:
		return _result(false, "编辑高度范围为-2～4，每图最多6层")
	_definition = _normalize(candidate)
	_stroke_active = false
	_stroke_before = {}
	_undo_stack.clear()
	_redo_stack.clear()
	mark_saved()
	return _result(true)

func set_title(title: String) -> Dictionary:
	title = title.strip_edges()
	if _definition.is_empty() or title.is_empty() or title.length() > 40:
		return _result(false, "标题须为1～40字")
	var next: Dictionary = export_definition()
	next.title = title
	return _commit(next)

func set_impact_enabled(enabled: bool) -> Dictionary:
	if _definition.is_empty(): return _result(false, "尚未新建")
	var next: Dictionary = export_definition()
	if enabled:
		if not next.required_features.has("impact_breaking"):
			next.required_features.append("impact_breaking")
		# 能力开关不赠送炸弹；预置collapse使归一化保留原库存。
		if not next.required_features.has("voxel_collapse"):
			next.required_features.append("voxel_collapse")
	else:
		next.required_features.erase("impact_breaking")
	return _commit(_normalize(next))

func make_copy() -> Dictionary:
	var next: Dictionary = export_definition()
	_last_id = maxi(_last_id + 1, Time.get_ticks_usec())
	next.id = "custom_%d_%d" % [int(Time.get_unix_time_from_system()), _last_id]
	next.revision = 1
	next.title = str(next.title).left(36) + " 副本"
	return _commit(next)

func load_draft(data: Dictionary) -> Dictionary:
	# 草稿允许缺少任务物或支撑；结构、类型、边界仍严格检查，避免坏JSON污染编辑会话。
	for key: String in Loader.REQUIRED_KEYS:
		if not data.has(key): return _result(false, "草稿缺少字段：" + key)
	for key: Variant in data:
		if key not in Loader.ROOT_KEYS and key not in ["rocks", "hazards", "ladders", "stations"]: return _result(false, "草稿含未知字段")
	if data.schema_version != 3 or data.rules_version != 2 or data.ruleset != "sokoban" or not _draft_integer(data.revision, 1, 2147483647) or not data.title is String or data.title.strip_edges().is_empty() or data.title.length() > 40:
		return _result(false, "草稿版本或标题无效")
	for key: String in ["id", "root_map_id", "active_actor_id"]:
		if not _draft_id(data[key]): return _result(false, "草稿ID无效")
	if not data.required_features is Array or not data.maps is Array or data.maps.size() != 1 or not data.maps[0] is Dictionary:
		return _result(false, "草稿地图结构无效")
	var allowed_features: Array = ["voxel_grid", "voxel_height", "voxel_collapse", "falling_rocks", "hazard_jets"]
	var prefix: Array = data.required_features.duplicate()
	var automatic: bool = prefix.has("automatic_mechanisms")
	if automatic:
		if prefix.back() != "automatic_mechanisms" or prefix.has("explicit_controls") or not prefix.has("contextual_climbing"): return _result(false, "自动能力顺序无效")
		prefix.pop_back()
	var explicit: bool = prefix.has("explicit_controls")
	if explicit:
		if prefix.back() != "explicit_controls" or not prefix.has("contextual_climbing"): return _result(false, "操作位能力顺序无效")
		prefix.pop_back()
	var contextual: bool = prefix.has("contextual_climbing")
	if contextual:
		if prefix.back() != "contextual_climbing": return _result(false, "草稿攀登能力顺序无效")
		prefix.pop_back()
		if not prefix.has("voxel_height"): return _result(false, "攀登需要高度能力")
	var power: bool = prefix.has("power_resources")
	if power:
		if prefix.back() != "power_resources": return _result(false, "草稿强化能力顺序无效")
		prefix.pop_back()
	var tagged: bool = prefix.has("tagged_goals")
	if tagged:
		if prefix.back() != "tagged_goals": return _result(false, "草稿标签能力顺序无效")
		prefix.pop_back()
	var weighted: bool = prefix.has("weighted_boxes")
	if weighted:
		if prefix.back() != "weighted_boxes": return _result(false, "草稿重量能力顺序无效")
		prefix.pop_back()
	var magnetic: bool = prefix.has("magnetic_tools")
	if magnetic:
		if prefix.back() != "magnetic_tools": return _result(false, "草稿磁力能力顺序无效")
		prefix.pop_back()
	var freeze: bool = prefix.has("ice_elements")
	if freeze:
		if prefix.back() != "ice_elements": return _result(false, "草稿冰元素能力顺序无效")
		prefix.pop_back()
	var fire: bool = prefix.has("fire_elements")
	if fire:
		if prefix.back() != "fire_elements": return _result(false, "草稿火能力顺序无效")
		prefix.pop_back()
	var water: bool = prefix.has("water_elements")
	if water:
		if prefix.back() != "water_elements": return _result(false, "草稿水元素能力顺序无效")
		prefix.pop_back()
	var impact: bool = prefix.has("impact_breaking")
	if impact:
		if prefix.back() != "impact_breaking": return _result(false, "草稿撞击能力顺序无效")
		prefix.pop_back()
	var glue: bool = prefix.has("glue_boxes")
	if glue:
		if prefix.back() != "glue_boxes": return _result(false, "草稿胶能力顺序无效")
		prefix.pop_back()
	var portals: bool = prefix.has("portal_tiles")
	if portals:
		if prefix.back() != "portal_tiles": return _result(false, "草稿传送能力顺序无效")
		prefix.pop_back()
	var ice: bool = prefix.has("ice_floors")
	if ice:
		if prefix.back() != "ice_floors": return _result(false, "草稿冰面能力顺序无效")
		prefix.pop_back()
	var springs: bool = prefix.has("spring_walls")
	if springs:
		if prefix.back() != "spring_walls": return _result(false, "草稿弹簧能力顺序无效")
		prefix.pop_back()
	if prefix.is_empty() or prefix != allowed_features.slice(0, prefix.size()) or ((springs or ice or portals or glue or water or fire or freeze or magnetic) and not prefix.has("voxel_height")): return _result(false, "草稿能力组合无效")
	if impact and not prefix.has("voxel_collapse"): return _result(false, "草稿撞击破坏需要坍塌能力")
	if data.has("metadata") and not data.metadata is Dictionary: return _result(false, "草稿metadata无效")
	var map: Dictionary = data.maps[0]
	if map.keys().size() != 3 or map.get("id") != data.root_map_id or not map.get("bounds") is Dictionary or not map.get("voxels") is Array:
		return _result(false, "草稿地图字段无效")
	var bounds: Dictionary = map.bounds
	if bounds.keys().size() != 4 or not _draft_integer(bounds.get("width"), 4, 24) or not _draft_integer(bounds.get("depth"), 4, 24) or not _draft_integer(bounds.get("min_h"), -2, 0) or not _draft_integer(bounds.get("height"), 4, 6) or bounds.min_h + bounds.height > 5 or map.voxels.size() > 24 * 24 * 6:
		return _result(false, "草稿尺寸无效，编辑范围为-1～4")
	var ids: Dictionary = {data.root_map_id: true}
	var cells: Dictionary = {}
	for voxel: Variant in map.voxels:
		if not voxel is Dictionary or voxel.keys().size() != 2 or voxel.get("kind") not in ["wall", "stone", "breakable", "lava", "frost", "pond", "glacier"] or not _draft_position(voxel.get("position"), bounds): return _result(false, "草稿体素无效")
		if voxel.kind in ["pond", "glacier"] and not freeze: return _result(false, "草稿缺少冰元素能力")
		if voxel.kind == "frost" and not fire: return _result(false, "草稿冰障缺少火能力")
		if voxel.kind == "lava" and not water: return _result(false, "草稿岩浆缺少水元素能力")
		var cell: String = str(voxel.position)
		if cells.has(cell): return _result(false, "草稿体素重复")
		cells[cell] = true
	# 先验证跨列表查询所需的形状，避免坏hazards在机关互斥检查中触发脚本错误。
	for group: String in ["features", "hazards"]:
		if not data.get(group, []) is Array: return _result(false, "草稿机关列表无效")
		for entry: Variant in data.get(group, []):
			if not entry is Dictionary or not entry.has("position"): return _result(false, "草稿机关结构无效")
	for group: String in ["actors", "boxes", "goals", "rocks", "hazards", "features"]:
		var entries: Variant = data.get(group, [])
		var maximum: int = {"actors": 1, "boxes": 12, "goals": 12, "rocks": 64, "hazards": 16, "features": 304, "pickups": 18, "ladders": 64, "stations": 64}[group]
		if not entries is Array or entries.size() > maximum: return _result(false, "草稿实体列表无效")
		for entity: Variant in entries:
			if not entity is Dictionary or not _draft_id(entity.get("id")) or ids.has(entity.get("id")) or entity.get("map_id") != data.root_map_id or not _draft_position(entity.get("position"), bounds): return _result(false, "草稿实体无效")
			ids[entity.id] = true
			if group != "actors" and entity.id == data.active_actor_id: return _result(false, "草稿角色ID被占用")
			var fields: Array = ["id", "map_id", "position"]
			if group == "actors":
				fields.append_array(["base_strength", "abilities"])
				if entity.id != data.active_actor_id or not _draft_integer(entity.get("base_strength"), 1, 2 if weighted else 1) or entity.get("abilities") not in ([[], ["power_push"]] if power else [[]]): return _result(false, "草稿角色属性无效")
			elif group == "boxes":
				fields.append_array(["tag", "weight", "handles"])
				if entity.has("material"):
					fields.append("material")
					if not magnetic or entity.material not in ["wood", "metal"]: return _result(false, "草稿材质无效")
				if entity.has("element"):
					fields.append("element")
					if entity.element not in ["none", "water", "fire", "ice"] or (entity.element == "water" and not water) or (entity.element == "fire" and not fire) or (entity.element == "ice" and not freeze): return _result(false, "草稿箱元素或能力无效")
				if (entity.get("tag") not in TAGS or (not tagged and entity.get("tag") != "neutral")) or not _draft_integer(entity.get("weight"), 1, 2 if weighted else 1) or entity.get("handles") != []: return _result(false, "草稿箱属性无效")
			elif group == "goals":
				fields.append("accept_tag")
				if (entity.get("accept_tag") not in TAGS or (not tagged and entity.get("accept_tag") != "neutral")): return _result(false, "草稿目标属性无效")
			elif group == "features":
				fields.append("kind")
				if not entity.get("kind") is String: return _result(false,"机关kind须字符串")
				if entity.kind in ["magnet","glue"] and not entity.get("mode") is String: return _result(false,"机关mode须字符串")
				if entity.get("kind") == "magnet":
					fields.append_array(["direction", "mode"])
					if automatic and entity.has("range"):
						fields.append("range")
						if not _draft_integer(entity.range,1,12): return _result(false,"磁体射程须1～12整数")
					if entity.get("direction") not in ["U", "D", "L", "R"] or entity.get("mode") not in (["attract"] if automatic else ["attract", "repel"]): return _result(false, "草稿磁体属性无效")
					if not map.voxels.any(func(v: Dictionary) -> bool: return v.position == entity.position and v.kind in ["wall", "stone"]): return _result(false, "草稿磁体缺少锚点")
				elif entity.get("kind") == "glue":
					fields.append_array(["direction", "mode"])
					if entity.has("turns"):
						fields.append("turns")
						if not _draft_integer(entity.turns, 0, 9): return _result(false, "草稿胶回合无效")
					if entity.get("direction") not in ["U", "D", "L", "R"] or entity.get("mode") not in (["bond", "split"] if automatic else ["bond", "anchor"]): return _result(false, "草稿胶属性无效")
					if not map.voxels.any(func(v: Dictionary) -> bool: return v.position == entity.position and v.kind in ["wall", "stone"]): return _result(false, "草稿胶缺少锚点")
				elif entity.get("kind") == "spring":
					fields.append_array(["direction", "range", "capacity"])
					if entity.get("direction") not in ["U", "D", "L", "R"] or not _draft_integer(entity.get("range"), 1, 12) or not _draft_integer(entity.get("capacity"), 1, 12): return _result(false, "草稿弹簧属性无效")
					if not map.voxels.any(func(v: Dictionary) -> bool: return v.position == entity.position and v.kind in ["wall", "stone"]): return _result(false, "草稿弹簧缺少锚点")
				elif entity.get("kind") in ["ice", "portal"]:
					if entity.kind == "portal":
						fields.append("pair_id")
						if not _draft_id(entity.get("pair_id")): return _result(false, "草稿传送配对ID无效")
					# 草稿可缺支撑，但站立格与能力必须先严格校验。
					if entity.position[2] < 0 or map.voxels.any(func(v: Dictionary) -> bool: return v.position == entity.position): return _result(false, "草稿地面机关站立格无效")
				else: return _result(false, "草稿机关类型无效")
				var colocated: int = 0
				for other: Variant in data.features:
					if other is Dictionary and other.get("position") == entity.position: colocated += 1
				if colocated > 1: return _result(false, "草稿机关重叠")
				for hazard: Dictionary in data.get("hazards", []):
					if hazard.position == entity.position: return _result(false, "草稿喷口与机关重叠")
			elif group == "hazards":
				fields.append_array(["direction", "range"])
				if entity.get("direction") not in ["U", "D", "L", "R"] or not _draft_integer(entity.get("range"), 1, 24): return _result(false, "草稿喷口属性无效")
			if entity.size() != fields.size(): return _result(false, "草稿实体字段无效")
	var has_water: bool = data.boxes.any(func(e: Dictionary) -> bool: return e.get("element", "none") == "water") or map.voxels.any(func(v: Dictionary) -> bool: return v.kind == "lava")
	var has_fire: bool = data.boxes.any(func(e: Dictionary) -> bool: return e.get("element", "none") == "fire") or map.voxels.any(func(v: Dictionary) -> bool: return v.kind == "frost")
	var has_freeze: bool = data.boxes.any(func(e: Dictionary) -> bool: return e.get("element", "none") == "ice") or map.voxels.any(func(v: Dictionary) -> bool: return v.kind in ["pond", "glacier"])
	if freeze != has_freeze: return _result(false, "草稿冰元素能力与内容不一致")
	if fire != has_fire: return _result(false, "草稿火能力与内容不一致")
	if water != has_water: return _result(false, "草稿水元素能力与内容不一致")
	if weighted != (data.boxes.any(func(e: Dictionary) -> bool: return e.weight == 2) or data.actors.any(func(e: Dictionary) -> bool: return e.base_strength == 2)): return _result(false, "草稿重量能力不一致")
	var ladder_errors: Array[String] = []
	Loader._validate_ladders(data, ids, ladder_errors)
	Loader._validate_stations(data, ids, ladder_errors, true)
	if not ladder_errors.is_empty(): return _result(false, "；".join(ladder_errors))
	var magnet_count: int = data.features.filter(func(e: Dictionary) -> bool: return e.kind == "magnet").size()
	if magnet_count > 16 or magnetic != (magnet_count > 0 or data.boxes.any(func(e: Dictionary) -> bool: return e.get("material") == "metal")): return _result(false, "草稿磁力能力不一致")
	var glue_count: int = data.features.filter(func(e: Dictionary) -> bool: return e.kind == "glue").size()
	var spring_count: int = data.features.filter(func(e: Dictionary) -> bool: return e.kind == "spring").size()
	var ice_count: int = data.features.filter(func(e: Dictionary) -> bool: return e.kind == "ice").size()
	var portal_count: int = data.features.filter(func(e: Dictionary) -> bool: return e.kind == "portal").size()
	if glue_count > 16 or glue != (glue_count > 0) or portal_count > 16 or portals != (portal_count > 0) or spring_count > 16 or ice_count > 256 or springs != (spring_count > 0) or ice != (ice_count > 0): return _result(false, "草稿机关数量或能力不一致")
	for key: String in (["gates", "containers"] if power else ["gates", "pickups", "containers"]):
		if data[key] != []: return _result(false, "草稿含未实现机制")
	var inventory: Variant = data.initial_inventory
	if not inventory is Dictionary or inventory.keys() != [data.active_actor_id] or not inventory[data.active_actor_id] is Dictionary: return _result(false, "草稿库存无效")
	var items: Dictionary = inventory[data.active_actor_id]
	if items.size() != 2 or not _draft_integer(items.get("wall_bomb"), 0, 9) or not _draft_integer(items.get("power_charge"), 0, 9 if power else 0): return _result(false, "草稿库存无效")
	if not data.pickups is Array or data.pickups.size() > 18: return _result(false, "草稿拾取数组无效")
	var totals: Dictionary = {"power_charge": int(items.power_charge), "wall_bomb": int(items.wall_bomb)}
	for pickup: Variant in data.pickups:
		if not pickup is Dictionary or pickup.size() != 5 or not _draft_id(pickup.get("id")) or ids.has(pickup.get("id")) or pickup.get("map_id") != data.root_map_id or not _draft_position(pickup.get("position"), bounds) or pickup.get("item") not in ["power_charge", "wall_bomb"] or not _draft_integer(pickup.get("amount"), 1, 9): return _result(false, "草稿拾取字段无效")
		ids[pickup.id] = true
		if pickup.item == "wall_bomb" and not prefix.has("voxel_collapse"): return _result(false, "炸弹拾取需要坍塌能力")
		totals[pickup.item] += int(pickup.amount)
	for total: int in totals.values():
		if total > 9: return _result(false, "库存与拾取超过9")
	_definition = _normalize(data.duplicate(true))
	_stroke_active = false
	_stroke_before = {}
	_undo_stack.clear()
	_redo_stack.clear()
	mark_saved()
	return _result(true)

static func _draft_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floor(value) and value >= minimum and value <= maximum

static func _draft_id(value: Variant) -> bool:
	if not value is String: return false
	var expression := RegEx.new()
	expression.compile("^[a-z0-9_-]{1,64}$")
	return expression.search(value) != null

static func _draft_position(value: Variant, bounds: Dictionary) -> bool:
	return value is Array and value.size() == 3 and _draft_integer(value[0], 0, int(bounds.width) - 1) and _draft_integer(value[1], 0, int(bounds.depth) - 1) and _draft_integer(value[2], int(bounds.min_h), int(bounds.min_h + bounds.height) - 1)

func begin_stroke() -> void:
	if _stroke_active: return
	_stroke_active = true
	_stroke_before = _definition.duplicate(true)

func cancel_stroke() -> bool:
	if not _stroke_active: return false
	_definition = _stroke_before
	_stroke_active = false
	_stroke_before = {}
	return true

func end_stroke() -> void:
	if not _stroke_active: return
	_stroke_active = false
	if _stroke_before != _definition:
		_undo_stack.append(_stroke_before)
		if _undo_stack.size() > HISTORY_CAP: _undo_stack.pop_front()
		_redo_stack.clear()
	_stroke_before = {}

func place(position: Vector3i, tool: String, direction: String = "R", spring_range: int = 3, capacity: int = 1, pair_id: String = "pair_a", glue_mode: String = "bond", turns: int = 0, tag: String = "neutral") -> Dictionary:
	return _paint_cell(position, tool, direction, false, spring_range, capacity, pair_id, glue_mode, turns, tag)

func paint(position: Vector3i, tool: String, direction: String = "R", spring_range: int = 3, capacity: int = 1, pair_id: String = "pair_a", glue_mode: String = "bond", turns: int = 0, tag: String = "neutral") -> Dictionary:
	return _paint_cell(position, tool, direction, true, spring_range, capacity, pair_id, glue_mode, turns, tag)

func _paint_cell(position: Vector3i, tool: String, direction: String, toggle: bool, spring_range: int, capacity: int, pair_id: String, glue_mode: String, turns: int, tag: String = "neutral") -> Dictionary:
	if _definition.get("required_features",[]).has("automatic_mechanisms"):
		if tool == "magnet_repel": return _result(false,"自动关只支持吸引磁体")
		turns = 0
	if tool == "glue_split":
		tool = "glue"
		glue_mode = "split"
	if tool.begins_with("station_"): return place_station(position, tool.trim_prefix("station_"))
	if _definition.is_empty() or tool not in ["air", "stone", "wall", "breakable", "actor", "box", "goal", "rock", "jet", "spring", "ice", "portal", "glue", "lava", "water_box", "frost", "fire_box", "pond", "ice_box", "metal_box", "magnet_attract", "magnet_repel", "heavy_box", "strong_actor", "power_charge", "wall_bomb", "ladder"]:
		return _result(false, "未知工具或尚未新建")
	if tag not in TAGS: return _result(false, "标签无效")
	var bounds: Dictionary = _definition.maps[0].bounds
	if position.x < 0 or position.y < 0 or position.x >= int(bounds.width) or position.y >= int(bounds.depth) or position.z < maxi(-2, int(bounds.min_h)) or position.z >= mini(5, int(bounds.min_h) + int(bounds.height)):
		return _result(false, "坐标越界")
	if tool == "glue" and (turns < 0 or turns > 9): return _result(false, "胶回合须为0～9")
	if tool == "glue" and glue_mode not in (["bond", "split"] if _definition.required_features.has("automatic_mechanisms") else ["bond", "anchor"]): return _result(false, "胶模式无效")
	if tool == "magnet_attract" and _definition.required_features.has("automatic_mechanisms") and (spring_range < 1 or spring_range > 12): return _result(false,"磁体射程须1～12")
	if tool == "spring" and (spring_range < 1 or spring_range > 12 or capacity < 1 or capacity > 12): return _result(false, "弹簧射程/承载须为1～12")
	if direction not in ["U", "D", "L", "R"]: return _result(false, "方向无效")
	if tool == "breakable" and (position.x == 0 or position.y == 0 or position.x == int(bounds.width) - 1 or position.y == int(bounds.depth) - 1):
		return _result(false, "边框不能使用可破坏体素")
	var next: Dictionary = export_definition()
	if tool == "ladder":
		if not next.required_features.has("contextual_climbing"): return _result(false, "旧关请保留原规则；新建关卡可用梯面")
		var point: Array = [position.x, position.y, position.z]
		var candidate: Dictionary = next.duplicate(true)
		_remove_at(candidate.ladders, point)
		candidate.ladders.append({"id": _entity_id(next, "ladder"), "map_id": next.root_map_id, "position": point, "direction": direction})
		var errors: Array[String] = []
		Loader._validate_ladders(candidate, {}, errors)
		if not errors.is_empty(): return _result(false, "；".join(errors))
		return _commit(candidate)
	if tool in ["power_charge", "wall_bomb"]:
		var point: Array = [position.x, position.y, position.z]
		_remove_at(next.pickups, point)
		next.pickups.append({"id": _entity_id(next, "pickup"), "map_id": next.root_map_id, "position": point, "item": tool, "amount": 1})
		if tool == "wall_bomb" and not next.required_features.has("voxel_collapse"): next.required_features.append("voxel_collapse")
		return _commit(_normalize(next))
	var cell: Array = [position.x, position.y, position.z]
	var voxels: Array = next.maps[0].voxels
	if tool in ["ice", "portal"]: return _paint_floor_feature(next, cell, toggle, tool, pair_id)
	var selected_tool: String = tool
	var strength: int = 2 if tool == "strong_actor" else 1
	if tool == "strong_actor": tool = "actor"
	var box_weight: int = 2 if tool == "heavy_box" else 1
	if tool == "heavy_box": tool = "box"
	var box_material: String = "metal" if tool == "metal_box" else "wood"
	var magnet_mode: String = "repel" if tool == "magnet_repel" else "attract"
	if tool == "metal_box": tool = "box"
	if tool in ["magnet_attract", "magnet_repel"]: tool = "magnet"
	var box_element: String = "water" if tool == "water_box" else ("fire" if tool == "fire_box" else ("ice" if tool == "ice_box" else "none"))
	if tool in ["water_box", "fire_box", "ice_box"]: tool = "box"
	var group: String = {"actor": "actors", "box": "boxes", "goal": "goals", "rock": "rocks", "jet": "hazards", "spring": "features", "glue": "features", "magnet": "features"}.get(tool, "")
	if tool == "air":
		_remove_at(voxels, cell)
		for key: String in ["actors", "boxes", "goals", "rocks", "hazards", "features", "pickups", "ladders", "stations"]: _remove_at(next.get(key, []), cell)
	elif group.is_empty():
		var same: bool = voxels.any(func(v: Dictionary) -> bool: return v.position == cell and v.kind == tool)
		if same and not toggle:
			var occupied: bool = false
			for key: String in ["actors", "boxes", "goals", "rocks", "hazards", "features", "pickups", "ladders", "stations"]:
				if next.get(key, []).any(func(e: Dictionary) -> bool: return e.position == cell): occupied = true
			if not occupied: return _result(true)
		_remove_at(voxels, cell)
		for key: String in ["actors", "boxes", "goals", "rocks", "hazards", "features", "pickups", "ladders", "stations"]: _remove_at(next.get(key, []), cell)
		if not same or not toggle: voxels.append({"position": cell, "kind": tool})
	else:
		if not next.has(group): next[group] = []
		# 明确的轻/重意图先应用；标签变化仍是独立覆画，不清除元素或材质。
		if group == "boxes":
			for existing: Dictionary in next.boxes:
				if existing.position != cell: continue
				var changed: bool = false
				if selected_tool in ["box", "heavy_box"] and existing.weight != box_weight:
					existing.weight = box_weight
					return _commit(_normalize(next))
				if existing.tag != tag:
					existing.tag = tag
					changed = true
				if changed: return _commit(_normalize(next))
				if selected_tool == "box":
					if existing.get("element", "none") != "none" or existing.get("material", "wood") != "wood":
						existing.erase("element")
						existing.erase("material")
					elif toggle: _remove_at(next.boxes, cell)
					return _commit(_normalize(next))
				if selected_tool == "heavy_box":
					if toggle: _remove_at(next.boxes, cell)
					return _commit(_normalize(next))
				if selected_tool not in ["box", "heavy_box"]:
					var same_properties: bool = existing.get("material", "wood") == box_material if selected_tool == "metal_box" else existing.get("element", "none") == box_element
					if same_properties and toggle: _remove_at(next.boxes, cell)
					else:
						if selected_tool == "metal_box": existing.material = box_material
						else: existing.element = box_element
					return _commit(_normalize(next))
		if group == "actors":
			for existing: Dictionary in next.actors:
				if existing.position == cell and existing.base_strength != strength:
					existing.base_strength = strength
					return _commit(_normalize(next))
		# 标签覆画只修改标签；保留原箱的元素、材质、ID及其他属性。
		if group in ["boxes", "goals"]:
			var tag_key: String = "tag" if group == "boxes" else "accept_tag"
			for existing: Dictionary in next[group]:
				if existing.position == cell and existing.get(tag_key, "neutral") != tag:
					existing[tag_key] = tag
					return _commit(_normalize(next))
		var same: bool = next[group].any(func(e: Dictionary) -> bool: return e.position == cell and (group != "features" or e.kind == tool) and (tool != "magnet" or e.mode == magnet_mode) and (group != "boxes" or (e.get("element", "none") == box_element and e.get("material", "wood") == box_material)))
		if same and (not toggle or tool in ["glue", "magnet"]):
			if tool == "magnet":
				for entity: Dictionary in next[group]:
					if entity.position == cell:
						entity.direction = direction
						entity.mode = magnet_mode
						if next.required_features.has("automatic_mechanisms"): entity["range"] = spring_range
			if tool == "glue":
				for entity: Dictionary in next[group]:
					if entity.position == cell:
						entity.direction = direction
						entity.mode = glue_mode
						if turns > 0: entity["turns"] = turns
						else: entity.erase("turns")
			if tool == "spring":
				for entity: Dictionary in next[group]:
					if entity.position == cell:
						entity.direction = direction
						entity.range = spring_range
						entity.capacity = capacity
			if tool == "jet":
				for entity: Dictionary in next[group]:
					if entity.position == cell:
						entity.direction = direction
						var distance: int = {"U": position.y, "D": int(bounds.depth) - 1 - position.y, "L": position.x, "R": int(bounds.width) - 1 - position.x}[direction]
						entity.range = clampi(distance, 1, 8)
			return _commit(_normalize(next))
		if same:
			_remove_at(next[group], cell)
		else:
			if tool in ["jet", "spring", "glue", "magnet"]:
				var fixed: bool = voxels.any(func(v: Dictionary) -> bool: return v.position == cell and v.kind in ["wall", "stone"])
				if not fixed:
					_remove_at(voxels, cell)
					voxels.append({"position": cell, "kind": "wall"})
			else: _remove_at(voxels, cell)
			for key: String in ["actors", "boxes", "goals", "rocks", "hazards", "features", "pickups", "ladders", "stations"]:
				if (tool == "goal" and key in ["actors", "boxes"]) or (tool in ["actor", "box"] and key == "goals"): continue
				if key == "features" and tool in ["actor", "box", "goal"]:
					next.features = next.features.filter(func(e: Dictionary) -> bool: return e.position != cell or e.kind in ["ice", "portal"])
				else: _remove_at(next.get(key, []), cell)
			var entity: Dictionary = {"id": _entity_id(next, tool), "map_id": next.root_map_id, "position": cell}
			if tool == "actor":
				entity.id = next.active_actor_id
				var abilities: Array = next.actors[0].abilities.duplicate() if not next.actors.is_empty() else []
				next.actors.clear()
				entity.merge({"base_strength": strength, "abilities": abilities})
			elif tool == "box":
				entity.merge({"tag": tag, "weight": box_weight, "handles": []})
				if box_element != "none": entity.element = box_element
				if box_material == "metal": entity.material = "metal"
			elif tool == "magnet":
				entity.merge({"kind": "magnet", "direction": direction, "mode": magnet_mode})
				if next.required_features.has("automatic_mechanisms"): entity["range"] = spring_range
			elif tool == "goal": entity.accept_tag = tag
			elif tool == "glue":
				entity.merge({"kind": "glue", "direction": direction, "mode": glue_mode})
				if turns > 0: entity["turns"] = turns
			elif tool == "spring": entity.merge({"kind": "spring", "direction": direction, "range": spring_range, "capacity": capacity})
			elif tool == "jet":
				entity.direction = direction
				var distance: int = {"U": position.y, "D": int(bounds.depth) - 1 - position.y, "L": position.x, "R": int(bounds.width) - 1 - position.x}[direction]
				entity.range = clampi(distance, 1, 8)
			next[group].append(entity)
	return _commit(_normalize(next))

func _paint_floor_feature(next: Dictionary, cell: Array, toggle: bool, kind: String, pair_id: String) -> Dictionary:
	if kind == "portal" and not _draft_id(pair_id): return _result(false, "配对ID须为1～64位小写字母、数字、下划线或短横线")
	if cell[2] < 0: return _result(false, "地面机关须位于高度0或以上")
	var same: bool = next.features.any(func(e: Dictionary) -> bool: return e.position == cell and e.kind == kind)
	if same:
		if not toggle:
			if kind == "portal":
				for feature: Dictionary in next.features:
					if feature.position == cell and feature.kind == "portal": feature.pair_id = pair_id
			return _commit(_normalize(next))
		_remove_at(next.features, cell)
		return _commit(_normalize(next))
	var below: Array = [cell[0], cell[1], cell[2] - 1]
	if below[2] < int(next.maps[0].bounds.min_h): return _result(false, "地面机关下格超出地图")
	# 补支撑不能静默覆盖下层实体、机关或墙体。
	for group: String in ["actors", "boxes", "goals", "rocks", "hazards", "features", "pickups", "ladders", "stations"]:
		if next.get(group, []).any(func(e: Dictionary) -> bool: return e.position == below): return _result(false, "地面机关下格已被占用")
	var voxels: Array = next.maps[0].voxels
	if voxels.any(func(v: Dictionary) -> bool: return v.position == below and v.kind not in ["stone", "breakable"]): return _result(false, "地面机关需要石块或可破坏支撑")
	if not voxels.any(func(v: Dictionary) -> bool: return v.position == below): voxels.append({"position": below, "kind": "stone"})
	_remove_at(voxels, cell)
	_remove_at(next.features, cell)
	_remove_at(next.get("hazards", []), cell)
	var feature: Dictionary = {"id": _entity_id(next, kind), "kind": kind, "map_id": next.root_map_id, "position": cell}
	if kind == "portal": feature.pair_id = pair_id
	next.features.append(feature)
	return _commit(_normalize(next))

func undo() -> bool:
	end_stroke()
	if _undo_stack.is_empty(): return false
	_redo_stack.append(_definition.duplicate(true))
	_definition = _undo_stack.pop_back()
	return true

func redo() -> bool:
	end_stroke()
	if _redo_stack.is_empty(): return false
	_undo_stack.append(_definition.duplicate(true))
	_definition = _redo_stack.pop_back()
	return true

func validate() -> Dictionary:
	return Loader.validate(export_definition())

func export_definition() -> Dictionary:
	return _normalize(_definition.duplicate(true)) if not _definition.is_empty() else {}

func is_dirty() -> bool:
	return _definition != _saved

func mark_saved() -> void:
	_saved = _definition.duplicate(true)

func _commit(next: Dictionary) -> Dictionary:
	for item: String in ["power_charge", "wall_bomb"]:
		var total: int = int(next.initial_inventory.get(next.active_actor_id, {}).get(item, 0))
		for pickup: Dictionary in next.pickups:
			if pickup.item == item: total += int(pickup.amount)
		if total > 9: return _result(false, "初始库存加拾取总量不能超过9")
	if next.features.filter(func(e: Dictionary) -> bool: return e.kind == "glue").size() > 16 or next.features.filter(func(e: Dictionary) -> bool: return e.kind == "portal").size() > 16 or next.features.filter(func(e: Dictionary) -> bool: return e.kind == "spring").size() > 16 or next.features.filter(func(e: Dictionary) -> bool: return e.kind == "ice").size() > 256: return _result(false, "机关数量已达上限")
	for group: String in ["actors", "boxes", "goals", "rocks", "hazards", "features", "pickups", "ladders", "stations"]:
		if next.get(group, []).size() > {"actors": 1, "boxes": 12, "goals": 12, "rocks": 64, "hazards": 16, "features": 304, "pickups": 18, "ladders": 64, "stations": 64}[group]:
			return _result(false, "实体数量已达上限：" + group)
	if next == _definition: return {"ok": true, "changed": false, "errors": []}
	if not _stroke_active:
		_undo_stack.append(_definition.duplicate(true))
		if _undo_stack.size() > HISTORY_CAP: _undo_stack.pop_front()
		_redo_stack.clear()
	_definition = next.duplicate(true)
	return {"ok": true, "changed": true, "errors": []}

static func _remove_at(items: Array, cell: Array) -> void:
	for i: int in range(items.size() - 1, -1, -1):
		if items[i].position == cell: items.remove_at(i)

static func _entity_id(data: Dictionary, prefix: String) -> String:
	var ids: Array = [data.root_map_id, data.active_actor_id]
	for key: String in ["actors", "boxes", "goals", "rocks", "hazards", "features", "pickups", "ladders", "stations"]:
		for entity: Dictionary in data.get(key, []): ids.append(entity.id)
	var index: int = 1
	while "%s_%d" % [prefix, index] in ids: index += 1
	return "%s_%d" % [prefix, index]

static func _normalize(data: Dictionary) -> Dictionary:
	# JSON解析出的整数可能由float承载；数组比较区分数值类型，先统一坐标以保证导入后擦除/命中一致。
	for voxel: Dictionary in data.maps[0].voxels:
		voxel.position = [int(voxel.position[0]), int(voxel.position[1]), int(voxel.position[2])]
	for group: String in ["actors", "boxes", "goals", "rocks", "hazards", "features", "pickups", "ladders", "stations"]:
		for entity: Dictionary in data.get(group, []):
			entity.position = [int(entity.position[0]), int(entity.position[1]), int(entity.position[2])]
			if group == "boxes": entity.weight = int(entity.weight)
			if group == "actors": entity.base_strength = int(entity.base_strength)
	for station: Dictionary in data.get("stations", []):
		if station.has("target_position"):
			station.target_position = [int(station.target_position[0]),int(station.target_position[1]),int(station.target_position[2])]
	for spring: Dictionary in data.get("features", []):
		if spring.kind == "glue" and spring.has("turns"): spring.turns = int(spring.turns)
		if spring.kind == "spring":
			spring.range = int(spring.range)
			spring.capacity = int(spring.capacity)
	if data.has("ladders"):
		data.ladders = data.ladders.filter(func(l: Dictionary) -> bool: return data.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.position == l.position and v.kind == "wall"))
	var springs: bool = data.features.any(func(e: Dictionary) -> bool: return e.kind == "spring")
	var ice: bool = data.features.any(func(e: Dictionary) -> bool: return e.kind == "ice")
	var glue: bool = data.features.any(func(e: Dictionary) -> bool: return e.kind == "glue")
	var portals: bool = data.features.any(func(e: Dictionary) -> bool: return e.kind == "portal")
	var jets: bool = not data.get("hazards", []).is_empty()
	var rocks: bool = jets or not data.get("rocks", []).is_empty()
	var impact: bool = data.required_features.has("impact_breaking")
	var collapse: bool = data.pickups.any(func(e: Dictionary) -> bool: return e.item == "wall_bomb") or impact or rocks or data.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.kind == "breakable")
	var had_collapse: bool = data.required_features.has("voxel_collapse")
	var water: bool = data.boxes.any(func(e: Dictionary) -> bool: return e.get("element", "none") == "water") or data.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.kind == "lava")
	var fire: bool = data.boxes.any(func(e: Dictionary) -> bool: return e.get("element", "none") == "fire") or data.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.kind == "frost")
	var freeze: bool = data.boxes.any(func(e: Dictionary) -> bool: return e.get("element", "none") == "ice") or data.maps[0].voxels.any(func(v: Dictionary) -> bool: return v.kind in ["pond", "glacier"])
	var magnetic: bool = data.features.any(func(e: Dictionary) -> bool: return e.kind == "magnet") or data.boxes.any(func(e: Dictionary) -> bool: return e.get("material") == "metal")
	var height: bool = magnetic or freeze or fire or water or data.required_features.has("voxel_height") or collapse or springs or ice or portals or glue
	for group: String in ["actors", "boxes", "goals"]:
		for entity: Dictionary in data[group]:
			if entity.position[2] != 0: height = true
	var power: bool = data.required_features.has("power_resources") or not data.pickups.is_empty() or data.actors.any(func(a: Dictionary) -> bool: return a.abilities.has("power_push"))
	var automatic: bool = data.required_features.has("automatic_mechanisms")
	var explicit: bool = data.required_features.has("explicit_controls")
	var contextual: bool = data.required_features.has("contextual_climbing")
	data.required_features = ["voxel_grid"]
	if height: data.required_features.append("voxel_height")
	if collapse: data.required_features.append("voxel_collapse")
	if rocks:
		data.required_features.append("falling_rocks")
		if not data.has("rocks"): data.rocks = []
	else: data.erase("rocks")
	if jets: data.required_features.append("hazard_jets")
	else: data.erase("hazards")
	if springs: data.required_features.append("spring_walls")
	if ice: data.required_features.append("ice_floors")
	if portals: data.required_features.append("portal_tiles")
	if glue: data.required_features.append("glue_boxes")
	if impact: data.required_features.append("impact_breaking")
	if water: data.required_features.append("water_elements")
	if fire: data.required_features.append("fire_elements")
	if freeze: data.required_features.append("ice_elements")
	if magnetic: data.required_features.append("magnetic_tools")
	else:
		for box: Dictionary in data.boxes: box.erase("material")
	if data.boxes.any(func(e: Dictionary) -> bool: return e.weight == 2) or data.actors.any(func(e: Dictionary) -> bool: return e.base_strength == 2):
		data.required_features.append("weighted_boxes")
	if not water and not fire and not freeze:
		for box: Dictionary in data.boxes: box.erase("element")
	if data.boxes.any(func(e: Dictionary) -> bool: return e.tag != "neutral") or data.goals.any(func(e: Dictionary) -> bool: return e.accept_tag != "neutral"):
		data.required_features.append("tagged_goals")
	if power: data.required_features.append("power_resources")
	if contextual: data.required_features.append("contextual_climbing")
	if automatic: data.required_features.append("automatic_mechanisms")
	elif explicit: data.required_features.append("explicit_controls")
	var actor_id: String = data.active_actor_id
	var inventory: Dictionary = data.initial_inventory.get(actor_id, {"wall_bomb": 0, "power_charge": 0})
	inventory.wall_bomb = int(inventory.wall_bomb) if collapse and had_collapse else (1 if collapse else 0)
	data.initial_inventory = {actor_id: inventory}
	return data

static func _result(ok: bool, error: String = "") -> Dictionary:
	return {"ok": ok, "changed": false, "errors": [] if error.is_empty() else [error]}

func configure_power(permitted: bool, amount: int) -> Dictionary:
	if _definition.is_empty() or _definition.actors.is_empty(): return _result(false, "先放置角色再配置资源")
	if amount < 0 or amount > 9: return _result(false, "强化数量须0～9")
	var next: Dictionary = export_definition()
	next.actors[0].abilities = ["power_push"] if permitted else []
	next.initial_inventory[next.active_actor_id].power_charge = amount
	if not next.required_features.has("power_resources"): next.required_features.append("power_resources")
	return _commit(_normalize(next))

func place_station(position: Vector3i, action: String) -> Dictionary:
	if not _definition.get("required_features", []).has("explicit_controls") and not _definition.required_features.has("automatic_mechanisms"): return _result(false, "旧关不自动升级操作位")
	if _definition.required_features.has("automatic_mechanisms") and action != "wall_bomb": return _result(false, "自动关仅保留爆破点")
	if action not in ["spring", "glue", "magnet", "wall_bomb", "power_push"]: return _result(false, "未知操作")
	var next: Dictionary = export_definition()
	var point: Array = [position.x, position.y, position.z]
	_remove_at(next.stations, point)
	var station: Dictionary = {"id":_entity_id(next,"station"),"map_id":next.root_map_id,"position":point,"action":action}
	if action == "wall_bomb": station["target_position"] = point.duplicate()
	elif action != "power_push": station["target_id"] = "unbound"
	if action == "power_push" and not next.required_features.has("power_resources"): next.required_features.insert(next.required_features.size()-2,"power_resources")
	next.stations.append(station)
	var errors: Array[String] = []
	Loader._validate_stations(next, {}, errors, true)
	if not errors.is_empty(): return _result(false, "；".join(errors))
	return _commit(next)

func bind_station(station_id: String, position: Vector3i) -> Dictionary:
	var next: Dictionary = export_definition()
	for station: Dictionary in next.get("stations", []):
		if station.id != station_id: continue
		if station.action == "power_push": return _result(true)
		if station.action == "wall_bomb": station.target_position = [position.x,position.y,position.z]
		else:
			var found: bool = false
			for feature: Dictionary in next.features:
				if feature.kind == station.action and feature.position == [position.x,position.y,position.z]:
					station.target_id = feature.id
					found = true
			if not found: return _result(false,"请选择同类目标")
		var errors: Array[String] = []
		Loader._validate_stations(next, {}, errors)
		if not errors.is_empty(): return _result(false,"；".join(errors))
		return _commit(next)
	return _result(false,"操作位已不存在")
