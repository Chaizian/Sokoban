class_name TutorialGuide
extends RefCounted
## 只保存本次展示阶段；调用方在重开时reset，传入命令后的权威态。
const Space = preload("res://scripts/core/cell_space.gd")
const World = preload("res://scripts/core/voxel_world.gd")
const REASONS: Dictionary = {
	"history_full": "本局操作已达上限，请按 Z 撤销或 R 重开。",
	"blocked_wall": "前方墙体挡路，无法移动", "blocked_box": "箱后空间不足，无法推动",
	"blocked_actor": "前方角色占位，无法移动", "unsupported_cell": "前方没有支撑，无法落脚",
	"insufficient_strength": "箱子过重，当前力量不足", "loaded_box": "箱顶有物体，暂不能推动",
	"blocked_climb": "攀登路径或落脚处被挡住", "unclimbable_wall": "此处没有可用的攀登面",
	"lava_contact": "落点接触岩浆，无法前进", "hazard_contact": "落点处于喷流危险范围",
	"blocked_portal_exit": "传送出口被占用，无法通过", "group_requires_transport": "组合箱需要借助机关运输",
	"glued_box": "箱子已被胶固定，无法推动", "no_station": "当前位置没有可用操作点",
	"group_too_heavy": "组合箱过重，当前力量不足", "blocked_fall": "下落路径被挡住，无法落脚",
	"crushed": "落物会压住角色，动作取消", "fell_out": "将跌出地图边界，动作取消",
	"invalid_landing": "落脚位置不合法，无法前进", "no_step": "前方没有可用的登高落脚点",
	"no_wall_bomb": "爆破次数已耗尽，无法引爆", "invalid_bomb_center": "附近没有可爆破的支撑块",
	"unsupported_command": "这里无法使用这个动作", "station_required": "需要站在对应操作点使用",
	"unsafe_automatic_result": "机关连锁结果不安全，已取消", "automatic_budget": "机关反复触发，本步已取消",
	"element_resolution_budget": "元素反复变化，本步已取消", "element_resolution_cycle": "元素反复变化，本步已取消",
	"automatic_command_required": "此机关自动运行，无需操作"}
# 逐关首次规则清单：不包含解法，所有说明均可在操作与图例重看。
const LEVEL_RULES: Dictionary = {
	"boxworld_001": ["方向键/WASD移动，站到箱后推动；箱子只能推，不能拉。", "把所有箱子推到目标框；Z撤销，R重开，Esc暂停。"],
	"c05_01": ["水箱接触岩浆会冷却成石路；箱子接触弹簧会弹射，进入冰面会滑行。", "所有带目标的货箱都要归位，包括用于铺路和运输的工具箱。"],
	"c05_02": ["E爆破支撑，落石会占住旧路；火箱接触冰障后将它融化。", "同高箱体可挡喷流，不能直接走进危险区；作为挡板的货箱也需要归位。"],
	"c05_03": ["胶合与拆胶双槽各一次，组合靠弹簧运输；拆开后再用磁力与传送。", "磁体持续吸引金属，木箱可以挡磁；留出侧向取货站位。"],
	"c05_04": ["火冰同时影响同格会抵消；冰箱接触水面会结冰，火箱接触冻面会融回水域。", "先取得稳定路线，再移开挡磁木箱；金属从侧面取出，远端目标先交付。"],
	"c05_05": ["先准备水火冰通路，再用一次胶合/拆胶与弹簧运输。", "爆破改路、木箱挡磁、传送与同高挡流会联动；先交货，最后回收低槽工具箱。"],
	"c01_01": ["方向键/WASD移动，站在箱后推动；每次只能推一箱，不能拉箱。", "把所有箱子送进目标框；Z撤销，R重开，Esc暂停。"],
	"c01_02": ["先为自己留出绕到箱后的位置，再决定推动顺序。"],
	"c01_03": ["箱子只能从背后推；送到目标前，先留出最后一推的站位。"],
	"c02_01": ["箱后有固定墙阻挡、无法推动时，继续朝箱子方向走可爬上箱顶；普通面不能爬墙，墙需梯子面。", "箱子可以垫脚、推落到低处；人和箱子需要支撑，箱顶有物体时不能推动底箱。"],
	"c02_02": ["站在爆破操作点按E直接引爆，消耗一次爆破；标记范围内的支撑块会消失。", "失去支撑的石块会下落并占位，不会随支撑一起消失；危险落物会使整步取消，Z可撤销。"],
	"c02_03": ["喷流沿箭头方向传播；同高度的箱子可以挡住喷流，不同高度挡不住。", "移开挡流箱会改变危险区；会让角色触险的整步动作直接取消，无需确认。"],
	"c03_01": ["箱子接触弹簧的作用面就自动沿箭头弹射，数字是射程；不需要按开关。", "进入冰面后持续滑行，遇阻停止；进入传送格会到配对出口，出口被占会阻挡。"],
	"c03_02": ["两箱占满绿色胶面的双槽后自动粘合；组合占满橙色拆胶双槽后分开，两种胶面各只能用一次。", "组合箱不能当普通单箱推动，需要借助弹簧整体运输；先看清双槽与箭头。"],
	"c03_03": ["组合仍整体运输；拆开后再分别利用冰面与成对传送格。"],
	"c04_01": ["水滴箱接触岩浆会把它冷却成石路；火焰箱接触冰障会使它融化。", "反应由相邻面接触自动发生，包括上下接触；不能直接走进岩浆，推箱后也要检查支撑。"],
	"c04_02": ["雪花箱接触水面会结成可支撑的冰；同样由接触自动触发。", "U形磁体一直开启，只吸作用线射程内的金属箱，木箱会挡磁力；无须按键，可以从侧面取货。"],
	"c04_03": ["火箱融化结冰的水面，冰箱使水结冰；两者同时影响同一格时反应抵消，该格保持原样。", "融冰会改变支撑；先分开冷热影响，再安排运输。"]}

static func rules_for(definition: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for text: String in LEVEL_RULES.get(str(definition.get("id", "")), []): lines.append(text)
	return lines

# 复习关保留完整帮助，但不在开场重复讲解。
const REVIEW_LEVELS: PackedStringArray = ["c01_02", "c01_03", "c03_03", "c05_01", "c05_02", "c05_03", "c05_04", "c05_05"]

const OPENING_TIPS: Dictionary = {
	"boxworld_001": "方向键 / WASD 移动、推箱。\n箱子只能推，不能拉。\n把所有箱子推到目标框。\nZ 撤销 · R 重开",
	"c01_01": "方向键 / WASD 移动、推箱。\n箱子只能推，不能拉。\n把所有箱子推到目标框。\nZ 撤销 · R 重开",
	"c02_01": "箱后有固定挡块时，朝箱子方向走可登顶；墙需梯面。\n箱子可以垫脚或推落；箱顶有物体时不能推底箱。",
	"c02_02": "站在爆破点按 E 直接引爆，消耗一次爆破。\n支撑消失后石块会下落占位；危险动作会取消，Z 可撤销。",
	"c02_03": "同高度的箱子可以挡住喷流。\n移开箱子会改变危险区；让角色触险的动作会取消。",
	"c03_01": "箱子碰到弹簧作用面就沿箭头弹射，数字是射程。\n冰面会滑行；双环格互相传送，出口需留空。",
	"c03_02": "两箱占满绿色双槽自动粘合，组合占满橙色双槽拆开；各用一次。\n组合箱需借助弹簧整体运输。",
	"c04_01": "水箱碰岩浆会冷却成石路，火箱碰冰障会使它融化。\n上下接触也会反应；留意支撑，角色不能进入岩浆。",
	"c04_02": "冰箱碰水面会结冰。\n磁体常开，只吸作用线内的金属箱；木箱挡磁，可从侧面取货。",
	"c04_03": "火箱能融化结冰水面；冷热同时影响一格时相消。\n融冰会失去支撑，先分开冷热影响再运输。"
}

const TOPIC_TITLES: Dictionary = {
	"boxworld_001":"经典推箱入门",
	"c01_01":"推箱入门", "c02_01":"箱顶与梯面", "c02_02":"爆破与落石",
	"c02_03":"同高挡喷流", "c03_01":"弹簧·冰面·传送", "c03_02":"粘合与拆胶",
	"c04_01":"水火与冰障", "c04_02":"结冰与磁力", "c04_03":"冷热抵消"
}

static func heading_for(definition: Dictionary) -> String:
	var id: String = str(definition.get("id", ""))
	return str(TOPIC_TITLES.get(id,"规则回顾" if REVIEW_LEVELS.has(id) else "规则说明"))

static func opening_for(definition: Dictionary) -> String:
	return str(OPENING_TIPS.get(str(definition.get("id", "")), ""))

var _level: String = ""
var _walked: bool = false
var _pushed: bool = false
var _undo_at: int = -1

func reset() -> void:
	_level = ""
	_walked = false
	_pushed = false
	_undo_at = -1

func present(definition: Dictionary, state: Dictionary, result: Dictionary = {}, command: Dictionary = {}) -> Dictionary:
	var identity: String = str(definition.get("id", "")) + ":" + str(state.get("level_hash", ""))
	var fresh: bool = identity != _level
	if fresh:
		reset()
		_level = identity
	var moves: int = int(state.get("move_count", 0))
	var pushes: int = int(state.get("push_count", 0))
	_walked = _walked or moves > 0 or pushes > 0 or command.get("type") == "undo"
	# 恢复已有推箱进度不补播首次推箱的提示。
	if fresh and pushes > 0: _pushed = true
	if state.get("completed", false) or state.get("failed", false) or state.get("status", "") in ["completed", "failed"]:
		return _card()
	var at: Variant = state.get("actors", {}).get(state.get("active_actor_id", ""))
	if result.has("accepted") and not result.accepted:
		var reason: String = str(result.get("reason", ""))
		return _card(str(REASONS.get(reason, "前方受阻，请换个方向尝试")), "blocked", null)
	if definition.get("id") in ["c01_01","boxworld_001"]:
		if pushes > 0 and not _pushed:
			_pushed = true
			_undo_at = moves
		if _undo_at >= 0 and moves == _undo_at and command.get("type") != "undo":
			return _card("推错了？可以按 Z 撤销", "undo", null)
		_undo_at = -1
		if not _walked: return _card("按方向键，试着移动一步", "move", at)
		if not _pushed:
			return _card("站到箱后，朝箱子方向推", "push", _nearest(definition.get("boxes", []), state.get("boxes", {}), state, at))
		var goals: Array = []
		for goal: Dictionary in definition.get("goals", []):
			var position: Vector3i = Space.from_array(goal.position)
			if not state.get("boxes", {}).values().has(position): goals.append(goal)
		return _card("把箱子推到发光边框里", "goal", _nearest(goals, {}, state, at))
	if at == null: return _card()
	if definition.get("id") == "c04_02" and int(state.get("action_count",0)) == 0:
		for box: Dictionary in definition.boxes:
			if box.get("element") == "ice" and _distance(at,state.boxes[box.id]) <= 1: return _card("冰箱碰到水面，会结成冰", "freeze", state.boxes[box.id])
	if definition.get("id") in ["c03_02", "c04_02"]:
		return _mechanism(definition, state, at)
	return _card()

func _mechanism(definition: Dictionary, state: Dictionary, at: Vector3i) -> Dictionary:
	var nearby: Array = []
	for feature: Dictionary in definition.get("features", []):
		if feature.map_id == state.active_map_id and feature.kind in ["glue", "magnet"] and _distance(at, Space.from_array(feature.position)) <= 4:
			nearby.append(feature)
	nearby.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: int = _distance(at, Space.from_array(a.position))
		var db: int = _distance(at, Space.from_array(b.position))
		return str(a.id) < str(b.id) if da == db else da < db)
	for feature: Dictionary in nearby:
		var position: Vector3i = Space.from_array(feature.position)
		if feature.kind == "glue" and definition.id == "c03_02":
			if state.get("automatic_consumed", []).has(feature.id): return _card("这处胶面已用过，不能再次触发", "glue_spent", position)
			return _card("两箱占满双槽，就会粘合" if feature.mode == "bond" else "组合到达拆胶双槽后分开", "glue", position)
		if feature.kind == "magnet" and definition.id == "c04_02":
			var world := World.new(definition, state)
			for distance: int in range(1, int(feature.get("range", 3)) + 1):
				var cell: Vector3i = position + Space.DIRECTIONS[feature.direction] * distance
				if not world.in_bounds(feature.map_id, cell) or world.is_solid(feature.map_id, cell): break
				var id: String = world.box_at(feature.map_id, cell)
				if id.is_empty(): continue
				for box: Dictionary in definition.boxes:
					if box.id == id and box.get("material", "wood") == "wood": return _card("木箱挡住了这条线的磁力", "magnet_blocked", cell)
				break
			return _card("磁体常开，只吸这条线的金属箱", "magnet", position)
	return _card()

func _nearest(entities: Array, positions: Dictionary, state: Dictionary, at: Variant) -> Variant:
	var best: Variant = null
	var distance: int = 2147483647
	if at == null: return null
	for entity: Dictionary in entities:
		if entity.get("map_id") != state.get("active_map_id"): continue
		var cell: Vector3i = positions.get(entity.id, Space.from_array(entity.position))
		var candidate: int = _distance(at, cell)
		if candidate < distance:
			distance = candidate
			best = cell
	return best

func _distance(a: Vector3i, b: Vector3i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y) + absi(a.z - b.z)

func _card(text: String = "", concept: String = "", target: Variant = null) -> Dictionary:
	return {"text": text, "concept": concept, "target": target}
