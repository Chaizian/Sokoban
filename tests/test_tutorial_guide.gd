extends SceneTree
const Guide = preload("res://scripts/ui/tutorial_guide.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var checks: int = 0
var failures: int = 0

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func snapshot(values: Array) -> String:
	var parts: PackedStringArray = []
	for value: Variant in values: parts.append(Codec.canonical(value))
	return "|".join(parts)

func _initialize() -> void:
	var loaded: Dictionary = Loader.load_file("res://data/levels/c01_01.json")
	check(loaded.ok, "first level loads")
	var definition: Dictionary = loaded.definition
	var state: Dictionary = Rules.build_initial_state(definition)
	var original: String = snapshot([definition, state])
	var guide := Guide.new()
	check(guide.present(definition, state).concept == "move", "opening movement")
	check(guide.present(definition, state).concept == "move", "opening stable")
	var result: Dictionary = Rules.apply_command(definition, state, {"type":"move", "direction":"U"})
	check(result.accepted, "walk accepted")
	state = result.state
	var card: Dictionary = guide.present(definition, state, result)
	check(card.concept == "push" and card.target == Vector3i(3,6,0), "nearest box after walk")
	# 首推通过公共规则执行；重置到初始位置仍不补播开场。
	state = Rules.build_initial_state(definition)
	check(guide.present(definition, state, {}, {"type":"undo"}).concept == "push", "undo never reopens movement")
	result = Rules.apply_command(definition, state, {"type":"move", "direction":"R"})
	check(result.accepted and result.is_push, "first push accepted")
	state = result.state
	check(guide.present(definition, state, result).concept == "undo", "first push undo tip")
	check(guide.present(definition, state).concept == "undo", "undo tip stable on refresh")
	result = Rules.apply_command(definition, state, {"type":"move", "direction":"U"})
	check(result.accepted, "next walk accepted")
	state = result.state
	check(guide.present(definition, state, result).concept == "goal", "goal follows undo tip")
	check(guide.present(definition, Rules.build_initial_state(definition), {}, {"type":"undo"}).concept == "goal", "undo does not replay old stages")
	guide.reset()
	check(guide.present(definition, state).concept == "goal", "restored pushes skip stale tips")
	var restored_walk: Dictionary = Rules.build_initial_state(definition)
	restored_walk.move_count = 4
	guide.reset()
	check(guide.present(definition, restored_walk).concept == "push", "restored walking skips opening")
	state.completed = true
	check(guide.present(definition, state).text == "", "completed silent")
	state.completed = false
	state.failed = true
	check(guide.present(definition, state).text == "", "failed silent")
	state.failed = false
	var rejected: Dictionary = {"accepted":false,"reason":"blocked_box"}
	var command: Dictionary = {"type":"move","direction":"R"}
	var before: String = snapshot([definition,state,rejected,command])
	card = guide.present(definition,state,rejected,command)
	check(card.text == "箱后空间不足，无法推动", "specific rejection without guessed intent")
	check(snapshot([definition,state,rejected,command]) == before, "all inputs unchanged")
	check(snapshot([definition,Rules.build_initial_state(definition)]) == original, "definition and initial hash unchanged")
	guide.reset()
	check(guide.present(definition,Rules.build_initial_state(definition)).concept == "move", "reset clears stage")
	for level: String in ["c03_02", "c04_02"]:
		loaded = Loader.load_file("res://data/levels/" + level + ".json")
		check(loaded.ok, level + " loads")
		definition = loaded.definition
		state = Rules.build_initial_state(definition)
		for feature: Dictionary in definition.features:
			if feature.kind not in ["glue","magnet"]: continue
			state.actors[state.active_actor_id] = Vector3i(feature.position[0],feature.position[1],feature.position[2]) + Vector3i(1,0,0)
			before = snapshot([definition,state])
			card = guide.present(definition,state)
			check(not card.text.is_empty(), level + " nearby card")
			check(card.size() == 3 and card.target is Vector3i and card.text.count("\n") <= 1, "single card contract")
			for forbidden: String in ["E", "Enter", "按磁", "按胶"]:
				check(not card.text.contains(forbidden), "no obsolete controls")
			check(snapshot([definition,state]) == before, "mechanism query readonly")
			if feature.kind == "glue":
				state.automatic_consumed = [feature.id]
				check(guide.present(definition,state).concept == "glue_spent", "consumption updates immediately")
				state.automatic_consumed = []
			else:
				var blocker: Vector3i = Vector3i(feature.position[0],feature.position[1],feature.position[2]) + Vector3i(0,1,0)
				state.boxes[definition.boxes[0].id] = blocker
				# 使用私有测试定义，不修改共享关卡。
				var wood_definition: Dictionary = definition.duplicate(true)
				wood_definition.boxes[0].material = "wood"
				check(guide.present(wood_definition,state).concept == "magnet_blocked", "actual wooden blocker")
		state.actors[state.active_actor_id] = Vector3i(100,100,0)
		check(guide.present(definition,state).text.is_empty(), "no distant mechanism lecture")
	for chapter: int in range(1,5):
		for number: int in range(1,4):
			var id: String = "c%02d_%02d" % [chapter,number]
			var lesson: Dictionary = Loader.load_file("res://data/levels/"+id+".json")
			check(lesson.ok and not Guide.rules_for(lesson.definition).is_empty(), id+" has explicit rules")
	for id: String in Guide.LEVEL_RULES:
		var item: Dictionary = {"id": id}
		var opening: String = Guide.opening_for(item)
		check(opening.is_empty() == Guide.REVIEW_LEVELS.has(id), id + " opening follows teaching sequence")
		for line: String in Guide.rules_for(item):
			check(not line.contains("没有新规则"), id + " player wording")
	check(Guide.opening_for({"id":"custom"}).is_empty(), "custom has no invented lesson")
	print("TutorialGuide: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
