extends RefCounted
## 仅由已接受命令调用一次；解胶后的重力、危险和胜利仍由外层事务结算。

static func advance(definition: Dictionary, state: Dictionary, events: Array[Dictionary]) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var output: Array[Dictionary] = events.duplicate(true)
	if not definition.get("required_features", []).has("glue_boxes"):
		return {"state": next, "events": output}
	var newborn: Dictionary = {}
	for event: Dictionary in events:
		if event.get("type") == "box_bonded" and event.has("group_id"):
			newborn[event.group_id] = true
	var groups: Dictionary = next.get("glue_groups", {})
	var ids: Array = groups.keys()
	ids.sort()
	for id: String in ids:
		var group: Dictionary = groups[id]
		# 永久胶不补写寿命；本次施胶显示配置初值。
		if newborn.has(id) or not group.has("turns_left"):
			continue
		group.turns_left -= 1
		if group.turns_left > 0:
			continue
		var members: Array = group.members.duplicate(true)
		var map_id: String = ""
		for box: Dictionary in definition.get("boxes", []):
			if members.has(box.id):
				map_id = box.map_id
				break
		groups.erase(id)
		output.append({"type": "glue_expired", "group_id": id, "members": members, "map_id": map_id})
	return {"state": next, "events": output}
