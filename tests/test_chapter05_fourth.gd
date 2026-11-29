extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Space = preload("res://scripts/core/cell_space.gd")
var session := Session.new()
var failures: int = 0
var checks: int = 0
var hashes: Array[String] = []
var reactions: Dictionary = {}
var deadline: int
func _initialize() -> void:
	deadline = Time.get_ticks_msec() + 45000
	var loaded: Dictionary = Loader.load_file("res://data/levels/c05_04.json")
	check(loaded.ok, "strict loader " + str(loaded.get("errors", [])))
	if not loaded.ok:
		quit(1)
		return
	session.configure(loaded.definition)
	hashes.append(Rules.fingerprint(session.state))
	if OS.get_cmdline_user_args().has("--generate"):
		# 仅寻路至预定推位；所有移动仍由公共事务验证，不写运行时坐标。
		act("U")
		act("D")
		push_box("ice", "D", 1)
		push_box("fire", "D", 6)
		push_box("fire", "L", 2)
		push_box("timber", "D", 3)
		push_box("metal", "D", 1)
		push_box("metal", "L", 6)
		push_box("timber", "U", 2)
		push_box("timber", "L", 5)
		if failures == 0 and session.state.completed:
			var file := FileAccess.open("res://docs/chapter05/c05_04-witness.json", FileAccess.WRITE)
			file.store_string(JSON.stringify({"commands":session.commands,"actions":session.state.action_count,"moves":session.state.move_count,"pushes":session.state.push_count}, "  ") + "\n")
			file.close()
	else:
		var witness: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter05/c05_04-witness.json"))
		for command: Dictionary in witness.commands:
			act(command.direction)
			if failures: break
		check(session.state.action_count == int(witness.actions) and session.state.move_count == int(witness.moves) and session.state.push_count == int(witness.pushes), "counters")
	print("FINAL ", session.state.boxes, " COUNTS ", [session.state.action_count,session.state.push_count])
	check(session.state.completed, "complete")
	check(reactions.get("element_conflict",0) >= 2 and reactions.get("voxel_frozen",0) == 1 and reactions.get("voxel_melted",0) == 1, "thermal stages " + str(reactions))
	var final_hash: String = Rules.fingerprint(session.state)
	var commands: Array = session.commands.duplicate(true)
	for index: int in range(hashes.size()-2,-1,-1):
		check(session.undo() and Rules.fingerprint(session.state) == hashes[index], "undo " + str(index))
	check(session.history.is_empty() and session.commands.is_empty(), "empty history")
	for command: Dictionary in commands: check(session.perform(command).accepted, "repeat")
	check(Rules.fingerprint(session.state) == final_hash, "deterministic")
	session.restart()
	check(Rules.fingerprint(session.state) == hashes[0], "restart")
	for disabled: String in ["fire", "ice", "magnet"]:
		var variant: Dictionary = loaded.definition.duplicate(true)
		for box: Dictionary in variant.boxes:
			if box.id == disabled: box.erase("element")
			if disabled == "magnet" and box.id == "metal": box.material = "wood"
		check(Loader.validate(variant).ok, "valid counterexample " + disabled)
		var probe := Session.new()
		probe.configure(variant)
		var stopped: int = 0
		for command: Dictionary in commands:
			var before: String = Rules.fingerprint(probe.state)
			var result: Dictionary = probe.perform(command)
			stopped += 1
			if not result.accepted:
				check(before == Rules.fingerprint(probe.state), "atomic rejection " + disabled)
				break
		check(not probe.state.completed, "witness needs " + disabled)
		print("COUNTEREXAMPLE ", disabled, " step=", stopped)

	print("C05_FOURTH checks=",checks," failures=",failures," reactions=",reactions," commands=",commands.size())
	quit(1 if failures else 0)
func act(direction: String) -> void:
	if failures: return
	var result: Dictionary = session.perform({"type":"move","direction":direction})
	check(result.accepted and not session.state.failed, "move " + direction + " " + result.reason + " " + str(session.state.actors) + " " + str(session.state.boxes))
	if not result.accepted: return
	for event: Dictionary in result.events: reactions[event.type] = reactions.get(event.type,0) + 1
	hashes.append(Rules.fingerprint(session.state))
	if session.commands.size() <= 2:
		check(session.state.cell_overrides.main.is_empty(), "observation preserves conflict terrain")
		check(session.state.boxes.metal == Vector3i(7,3,0), "wood shields metal")
	if session.commands.size() == 3:
		check(session.state.cell_overrides.main.get(Vector3i(6,4,-1)) == "glacier", "bridge frozen")
		check(session.state.cell_overrides.main.get(Vector3i(4,3,0)) == "air", "fire exit melts")
		check(session.state.boxes.ice == Vector3i(5,4,-1), "ice delivered in lower socket")
func push_box(id: String, direction: String, count: int) -> void:
	for n: int in range(count):
		if failures: return
		var target: Vector3i = session.state.boxes[id] - Space.DIRECTIONS[direction]
		walk_to(target)
		act(direction)
func walk_to(target: Vector3i) -> void:
	var queue: Array = [{"state":session.state,"path":""}]
	var seen: Dictionary = {session.state.actors.actor_1:true}
	var cursor: int = 0
	while cursor < queue.size() and cursor < 600 and Time.get_ticks_msec() < deadline:
		var node: Dictionary = queue[cursor]
		cursor += 1
		if node.state.actors.actor_1 == target:
			for direction: String in node.path: act(direction)
			return
		for direction: String in ["U","D","L","R"]:
			var result: Dictionary = Rules.apply_command(session.definition,node.state,{"type":"move","direction":direction})
			if not result.accepted or result.state.boxes != session.state.boxes: continue
			var at: Vector3i = result.state.actors.actor_1
			if seen.has(at): continue
			seen[at] = true
			queue.append({"state":result.state,"path":node.path+direction})
	check(false,"cannot reach " + str(target))
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("C05_FOURTH FAIL " + label)
