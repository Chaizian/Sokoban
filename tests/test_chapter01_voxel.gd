extends SceneTree
## 独立二维求解器生成的固定轨迹作oracle，不依赖外部skill运行。
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var oracle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/chapter01_oracle.json"))
	for id: String in oracle.levels:
		var native: Dictionary = Loader.load_file("res://data/levels/" + id + ".json")
		var legacy: Dictionary = Loader.load_file("res://docs/chapter01/" + id + ".json")
		check(native.ok and legacy.ok, id + " native and import load")
		if not native.ok or not legacy.ok:
			continue
		check(Codec.content_hash(native.definition) == Codec.content_hash(legacy.definition), id + " native/import semantic equivalence")
		var session := Session.new()
		var imported := Session.new()
		session.configure(native.definition)
		imported.configure(legacy.definition)
		var initial: String = Rules.fingerprint(session.state)
		var trace: Dictionary = oracle.levels[id]
		for index: int in range(trace.commands.length()):
			var command: Dictionary = {"type": "move", "direction": trace.commands[index]}
			check(session.perform(command).accepted and imported.perform(command).accepted, id + " legal step %d" % index)
			check(Rules.fingerprint(session.state) == Rules.fingerprint(imported.state), id + " import state parity")
			var frame: Dictionary = trace.frames[index]
			check(session.state.actors.actor_1 == Vector3i(int(frame.actor[0]), int(frame.actor[1]), 0), id + " actor agrees with independent oracle")
			var boxes: Array = []
			for cell: Vector3i in session.state.boxes.values():
				check(cell.z == 0, id + " no unexpected height movement")
				boxes.append([cell.x, cell.y])
			boxes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
			check(Codec.canonical(boxes) == Codec.canonical(frame.boxes), id + " boxes agree with independent oracle")
			check(session.state.completed == frame.completed, id + " exact victory step")
		check(session.state.move_count == int(trace.moves) and session.state.push_count == int(trace.pushes), id + " counts")
		var final_hash: String = Rules.fingerprint(session.state)
		for index: int in range(trace.commands.length()):
			check(session.undo(), id + " full undo")
		check(Rules.fingerprint(session.state) == initial, id + " exact initial snapshot")
		for direction: String in str(trace.commands):
			session.perform({"type": "move", "direction": direction})
		check(Rules.fingerprint(session.state) == final_hash, id + " deterministic second replay")
	print("CHAPTER01_VOXEL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CHAPTER01_VOXEL FAIL: " + message)
