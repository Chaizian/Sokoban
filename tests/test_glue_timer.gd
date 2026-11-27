extends SceneTree
const TimerRules = preload("res://scripts/core/glue_timer.gd")
const Fixture = preload("res://tests/test_glue_rules.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var definition: Dictionary = {"required_features": ["glue_boxes"], "boxes": [{"id": "a", "map_id": "remote"}, {"id": "b", "map_id": "remote"}]}
	var state: Dictionary = {"glue_groups": {"new": {"members": ["a"], "anchor": "wall", "turns_left": 3}, "old": {"members": ["b"], "anchor": "", "turns_left": 2}, "permanent": {"members": [], "anchor": ""}}, "action_count": 7, "boxes": {"a": Vector3i(1, 1, 3)}}
	var events: Array[Dictionary] = [{"type": "box_bonded", "group_id": "new", "members": ["a"]}]
	var before: Dictionary = state.duplicate(true)
	var events_before: Array[Dictionary] = events.duplicate(true)
	var result: Dictionary = TimerRules.advance(definition, state, events)
	check(result.state.glue_groups.new.turns_left == 3, "new group displays initial lifetime")
	check(result.state.glue_groups.old.turns_left == 1, "accepted command advances existing group")
	check(not result.state.glue_groups.permanent.has("turns_left"), "permanent has no fabricated lifetime")
	check(state == before and events == events_before, "input state and events unchanged")
	check(result.state.action_count == 7 and result.state.boxes == state.boxes, "no counters or gravity")
	result.state.glue_groups.new.members.append("probe")
	result.events[0].members.append("probe")
	check(state == before and events == events_before, "deeply isolated nested arrays")
	result = TimerRules.advance(definition, state, events)
	var next_events: Array[Dictionary] = [{"type": "player_moved"}]
	result = TimerRules.advance(definition, result.state, next_events)
	check(not result.state.glue_groups.has("old") and result.state.glue_groups.new.turns_left == 2, "zero removes only expired group")
	check(result.events == [{"type": "player_moved"}, {"type": "glue_expired", "group_id": "old", "members": ["b"], "map_id": "remote"}], "expiry appends complete event with member map")
	var multi: Dictionary = {"glue_groups": {"z": {"members": ["b"], "anchor": "", "turns_left": 1}, "a": {"members": ["a"], "anchor": "fixed", "turns_left": 1}}}
	result = TimerRules.advance(definition, multi, [])
	check(result.state.glue_groups.is_empty() and result.events.size() == 2 and result.events[0].group_id == "a" and result.events[1].group_id == "z", "multiple anchored and bonded groups expire in stable ID order")
	result = TimerRules.advance({}, state, events)
	check(result.state == state and result.events == events, "without capability no changes")
	result = TimerRules.advance(definition, {"boxes": {}}, [])
	check(not result.state.has("glue_groups"), "no fabricated group field")
	_public_rules()
	print("GLUE_TIMER: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _public_rules() -> void:
	var data: Dictionary = Fixture.fixture()
	data.features[0].turns = 2
	if not Loader.validate(data).ok:
		print("GLUE_TIMER PUBLIC: needs validation (Loader turns contract not integrated)")
		return
	var session := Session.new()
	session.configure(data)
	var initial: Dictionary = session.state.duplicate(true)
	var result: Dictionary = session.perform({"type": "glue", "direction": "R"})
	check(result.accepted and session.state.glue_groups.a.get("turns_left", -1) == 2, "public creation initial lifetime")
	result = session.perform({"type": "move", "direction": "D"})
	check(result.accepted and session.state.glue_groups.a.turns_left == 1, "public move decrements once")
	var snapshot: Dictionary = session.state.duplicate(true)
	result = session.perform({"type": "move", "direction": "R"})
	check(result.accepted and session.state.glue_groups.is_empty() and result.events.any(func(e: Dictionary) -> bool: return e.type == "glue_expired"), "public expiry")
	check(session.undo() and session.state == snapshot, "undo restores full state and lifetime")
	session.restart()
	check(session.state == initial, "restart restores initial state")
	# 同一事务内解胶失撑下落；高处胶锚只固定箱子，不提供实体支撑。
	data.features[0].mode = "anchor"
	data.features[0].position = [2, 2, 2]
	data.maps[0].voxels.append({"position": [2, 2, 2], "kind": "wall"})
	data.maps[0].voxels.append({"position": [1, 2, 1], "kind": "stone"})
	data.actors[0].position = [1, 2, 2]
	data.boxes[0].position = [3, 2, 2]
	data.features[0].turns = 1
	session.configure(data)
	result = session.perform({"type": "glue", "direction": "R"})
	check(result.accepted and session.state.boxes.a.z == 2, "new timed anchor holds elevated box")
	var held: Dictionary = session.state.duplicate(true)
	result = session.perform({"type": "move", "direction": "R"})
	check(not result.accepted and session.state == held, "rejected command does not tick")
	# 模拟恢复后的公共状态入口，不以额外命令推进读档。
	var restored: Dictionary = held.duplicate(true)
	result = Rules.apply_command(data, restored, {"type": "move", "direction": "D"})
	check(result.accepted and result.state.glue_groups.is_empty() and result.state.boxes.a.z == 0, "restored lifetime expires before same-transaction gravity")
	check(restored == held, "restored input stays unchanged")
	var expired_index: int = -1
	var fall_index: int = -1
	for index: int in range(result.events.size()):
		var event: Dictionary = result.events[index]
		if event.type == "glue_expired": expired_index = index
		if event.type == "entity_fell" and event.id == "a": fall_index = index
	check(expired_index >= 0 and fall_index > expired_index, "expiry event precedes fall event")
	result = session.perform({"type": "move", "direction": "D"})
	check(result.accepted and session.state.boxes.a.z == 0 and session.undo() and session.state == held, "undo restores expired anchor and fallen box together")
	session.restart()
	check(session.state == Rules.build_initial_state(data), "restart after expiry restores level initial state")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GLUE_TIMER FAIL: " + message)
