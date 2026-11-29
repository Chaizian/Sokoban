extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const GamePage = preload("res://scripts/ui/game_page.gd")
const Harness = preload("res://tests/ui_harness.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(40).timeout.connect(func() -> void: quit(2))
	var loaded: Dictionary = Loader.load_file("res://data/demos/chapter04_third_preview.json")
	check(loaded.ok, "strict loader " + str(loaded.get("errors", [])))
	if not loaded.ok:
		quit(1)
		return
	var witness: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/chapter04_revision1/c04_03-witness.json"))
	var session := Session.new()
	session.configure(loaded.definition)
	var hashes: Array[String] = [Rules.fingerprint(session.state)]
	var cooled: int = 0
	var melted: int = 0
	var conflicts: int = 0
	for index: int in range(witness.commands.size()):
		var command: Dictionary = witness.commands[index]
		var result: Dictionary = session.perform(command)
		check(result.accepted and not session.state.failed, "step %d %s reason=%s actor=%s boxes=%s" % [index + 1, command, result.reason, session.state.actors, session.state.boxes])
		if not result.accepted or session.state.failed: break
		for event: Dictionary in result.events:
			if event.type == "voxel_frozen": cooled += 1
			if event.type == "voxel_melted": melted += 1
			if event.type == "element_conflict": conflicts += 1
		if index < 2:
			check(result.events.any(func(e: Dictionary) -> bool: return e.type == "element_conflict"), "observation conflict step " + str(index + 1))
			check(session.state.boxes.cargo_a == Vector3i(3,3,1), "conflict preserves raised cargo")
		if index == 2:
			check(session.state.cell_overrides.main.get(Vector3i(3,4,-1)) == "glacier", "pond freezes below target")
			check(session.state.cell_overrides.main.get(Vector3i(3,3,0)) == "air" and session.state.boxes.cargo_a == Vector3i(3,3,0), "melt drops cargo atomically")
		if index == 5: check(session.state.boxes.cargo_a == Vector3i(3,5,0), "first cargo crosses shared ice to far goal")
		if index == 17: check(session.state.boxes.cargo_b == Vector3i(3,4,0), "delivered first cargo stops second on glacier goal")
		hashes.append(Rules.fingerprint(session.state))
		print("STEP ", index + 1, " ", session.state.actors, " ", session.state.boxes)
	check(session.state.completed, "complete")
	print("COUNTS ", [session.state.action_count, session.state.move_count, session.state.push_count], " REACTIONS ", [cooled, melted])
	check(session.state.action_count == witness.actions and session.state.move_count == witness.moves and session.state.push_count == witness.pushes, "witness counters")
	check(cooled == 1 and melted == 1 and conflicts >= 2, "cold/hot reactions and initial conflicts")
	print("CONFLICTS ", conflicts)
	var final_hash: String = Rules.fingerprint(session.state)
	for index: int in range(hashes.size() - 2, -1, -1):
		check(session.undo() and Rules.fingerprint(session.state) == hashes[index], "full state undo " + str(index))
	check(session.history.is_empty() and session.commands.is_empty(), "history cleared")
	if hashes.size() == witness.commands.size() + 1:
		for command: Dictionary in witness.commands: check(session.perform(command).accepted, "repeat command")
		check(session.state.completed and Rules.fingerprint(session.state) == final_hash, "deterministic replay")
	check(session.state.boxes.size() == 4 and session.state.boxes.fire == Vector3i(2,2,0) and session.state.boxes.ice == Vector3i(4,4,-1), "sources preserved and delivered")
	session.restart()
	check(Rules.fingerprint(session.state) == hashes[0] and session.history.is_empty(), "restart full initial state")
	# 只移除对应源属性，检查同一见证；不搜索全解空间。
	for disabled: String in ["ice", "fire"]:
		var variant: Dictionary = loaded.definition.duplicate(true)
		for box: Dictionary in variant.boxes:
			if disabled == "ice" and box.id == "ice": box.erase("element")
			if disabled == "fire" and box.id == "fire": box.erase("element")
		check(Loader.validate(variant).ok, disabled + " variant strict valid")
		var probe := Session.new()
		probe.configure(variant)
		var stopped: int = 0
		for index: int in range(witness.commands.size()):
			var before: String = Rules.fingerprint(probe.state)
			var result: Dictionary = probe.perform(witness.commands[index])
			if not result.accepted:
				check(Rules.fingerprint(probe.state) == before, disabled + " rejection atomic")
				stopped = index + 1
				break
			if probe.state.failed:
				check(probe.undo() and Rules.fingerprint(probe.state) == before, disabled + " failure undo")
				stopped = index + 1
				break
		check(stopped > 0 and not probe.state.completed, disabled + " targeted counterexample")
		print("COUNTEREXAMPLE ", disabled, " stopped at ", stopped)
	# Headless创建真实GamePage并走其命令入口；验证Label内容，不声称图形可读性。
	Harness.isolate_window(self)
	var page := GamePage.new()
	page.level_definition = loaded.definition
	page.demo_mode = true
	root.add_child(page)
	await process_frame
	check(page._loaded, "HUD page loads")
	for index: int in range(2):
		page._attempt(witness.commands[index])
		check(page._status.text.contains("相消") and page._status.is_visible_in_tree(), "HUD conflict hint step " + str(index + 1))
		print("HUD ", index + 1, " ", page._status.text)
	page.queue_free()
	await process_frame
	print("CHAPTER04_THIRD: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAPTER04_THIRD FAIL: " + label)

