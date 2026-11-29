extends RefCounted
## 单命令只读预测。缓存属于调用方实例；所有正式结算只走公共规则。
const Rules = preload("res://scripts/core/rule_engine.gd")
const PATH_TYPES: Array[String] = ["player_moved", "player_climbed", "box_pushed", "box_moved", "entity_fell", "box_launched", "entity_slid", "entity_teleported"]
var _key: String = ""
var _cached: Dictionary = {}

func inspect(definition: Dictionary, state: Dictionary, command: Dictionary) -> Dictionary:
	# 二进制编码包含所有字段、数组顺序及计数，不使用会忽略展示字段的关卡hash。
	var fingerprint: String = _digest([definition, state, command])
	if fingerprint == _key:
		return _cached.duplicate(true)
	var result: Dictionary = {"status":"unavailable", "accepted":false, "reason":"unsupported_preview_command", "command":command.duplicate(true), "fingerprint":fingerprint, "final_state":state.duplicate(true), "events":[], "paths":[], "consumption":{}}
	if command.get("type") in ["move", "operate"]:
		var outcome: Dictionary = Rules.apply_command(definition.duplicate(true), state.duplicate(true), command.duplicate(true))
		result.accepted = outcome.accepted
		result.reason = outcome.reason
		result.status = "ready" if outcome.accepted else "blocked"
		# 结算保护不是几何阻挡；不缩减公共规则预算，也不伪造部分路线。
		if str(outcome.reason).contains("budget") or outcome.reason == "automatic_cycle":
			result.status = "unavailable"
		result.final_state = outcome.state.duplicate(true)
		result.events = outcome.events.duplicate(true)
		result.paths = _paths(outcome.events)
		result.consumption = _consumption(state, outcome.state)
	_key = fingerprint
	_cached = result.duplicate(true)
	return result

func _digest(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(value))
	return context.finish().hex_encode()

func _paths(events: Array) -> Array[Dictionary]:
	var paths: Array[Dictionary] = []
	for event: Dictionary in events:
		if event.get("type") not in PATH_TYPES: continue
		if not event.get("from") is Vector3i or not event.get("to") is Vector3i: continue
		var from: Vector3i = event.from
		# 弹射/滑行使用规则给出的真实途经格，绝不由终点插值。
		for to: Vector3i in event.get("path", []):
			if to != from:
				paths.append({"id":event.id, "map_id":event.map_id, "from":from, "to":to, "type":event.type})
			from = to
		if from != event.to:
			paths.append({"id":event.id, "map_id":event.map_id, "from":from, "to":event.to, "type":event.type})
	return paths

func _consumption(before: Dictionary, after: Dictionary) -> Dictionary:
	var changes: Dictionary = {}
	var old: Dictionary = before.get("inventory", {})
	var current: Dictionary = after.get("inventory", {})
	var actors: Dictionary = old.duplicate(true)
	actors.merge(current)
	for actor_id: String in actors:
		var items: Dictionary = old.get(actor_id, {}).duplicate(true)
		items.merge(current.get(actor_id, {}))
		var delta: Dictionary = {}
		for item: String in items:
			var spent: int = int(old.get(actor_id, {}).get(item, 0)) - int(current.get(actor_id, {}).get(item, 0))
			if spent != 0: delta[item] = spent
		if not delta.is_empty(): changes[actor_id] = delta
	return changes
