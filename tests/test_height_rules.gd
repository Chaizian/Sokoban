extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var data: Dictionary = fixture()
	if OS.get_cmdline_user_args().has("--write-demo"):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/demos"))
		var file := FileAccess.open("res://data/demos/height_demo.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(data, "  ") + "\n")
		file.close()
	check(Loader.validate(data).ok, "height capability is explicitly supported")
	var session := Session.new()
	session.configure(data)
	var initial: String = Rules.fingerprint(session.state)
	check(session.perform({"type": "climb", "direction": "R"}).accepted, "explicit climb onto crate")
	check(session.state.actors.actor_1 == Vector3i(1, 3, 1), "climb gains exactly one height")
	check(session.undo() and Rules.fingerprint(session.state) == initial, "climb undo restores full state")
	for command: Dictionary in witness():
		check(session.perform(command).accepted, "demo witness accepted: " + str(command))
	check(session.state.completed and session.state.push_count == 3 and session.state.action_count == 8, "both crates arrive; falls do not consume extra turns")
	check(session.state.boxes.box_2 == Vector3i(3, 2, 0), "upper crate falls two cells to goal")
	while not session.history.is_empty():
		check(session.undo(), "undo each full transaction")
	check(Rules.fingerprint(session.state) == initial, "entire witness undo restores initial hash")
	var flat: Dictionary = data.duplicate(true)
	flat.required_features = ["voxel_grid"]
	check(not Rules.apply_command(flat, session.state, {"type": "climb", "direction": "R"}).accepted, "chapter one cannot climb")
	# 移动下箱时上方有人：不能抽走其支撑。
	var loaded: Dictionary = session.state.duplicate(true)
	loaded.actors.actor_1 = Vector3i(0, 3, 0)
	loaded.boxes.box_2 = Vector3i(1, 3, 1)
	check(not Rules.apply_command(data, loaded, {"type": "move", "direction": "R"}).accepted, "loaded crate blocks push")
	# 推出地图底部是有效失败事务，保留并允许撤销。
	var pit: Dictionary = data.duplicate(true)
	pit.maps[0].voxels = pit.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [3, 2, -1])
	session.configure(pit)
	for command: Dictionary in witness().slice(0, 3):
		session.perform(command)
	check(session.state.failed and not session.state.completed, "fall out of bounds is failure before victory")
	check(not session.perform({"type": "move", "direction": "L"}).accepted, "failed state rejects gameplay")
	check(session.undo() and not session.state.failed, "undo fatal fall restores safe state")
	_more_boundaries(data)
	_resume(data)
	_long_history(data)
	print("HEIGHT_RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _long_history(data: Dictionary) -> void:
	var session := Session.new()
	session.configure(data)
	var initial: String = Rules.fingerprint(session.state)
	var random := RandomNumberGenerator.new()
	random.seed = 250115
	var accepted: int = 0
	for index: int in range(4000):
		var before: String = Rules.fingerprint(session.state)
		var directions: Array[String] = ["U", "D", "L", "R"]
		var result: Dictionary = session.perform({"type": "move" if random.randi_range(0, 3) else "climb", "direction": directions[random.randi_range(0, 3)]})
		if result.accepted:
			accepted += 1
			check(session.undo() and Rules.fingerprint(session.state) == before, "seed250115 height move undo is exact")
		else:
			check(Rules.fingerprint(session.state) == before, "seed250115 rejected command is immutable")
		if accepted >= 1000:
			break
	check(accepted >= 1000 and Rules.fingerprint(session.state) == initial, "at least1000 accepted height actions undo exactly")

func _more_boundaries(data: Dictionary) -> void:
	var session := Session.new()
	session.configure(data)
	var before: String = Rules.fingerprint(session.state)
	check(not session.perform({"type": "climb", "direction": "U"}).accepted, "cannot climb empty air")
	check(Rules.fingerprint(session.state) == before and session.history.is_empty(), "rejection changes neither state nor history")
	var roof: Dictionary = data.duplicate(true)
	roof.maps[0].voxels.append({"position": [0, 3, 1], "kind": "stone"})
	session.configure(roof)
	check(not session.perform({"type": "climb", "direction": "R"}).accepted, "overhead ceiling blocks climb path")
	session.configure(data)
	session.perform({"type": "climb", "direction": "R"})
	check(not session.perform({"type": "move", "direction": "U"}).accepted, "ordinary move cannot push crate uphill or auto-climb")
	# 高箱落在低箱顶上；同一水平投影不意味着重叠。
	var stacked: Dictionary = data.duplicate(true)
	stacked.boxes[0].position = [3, 2, 0]
	session.configure(stacked)
	session.state.actors.actor_1 = Vector3i(1, 2, 2)
	var result: Dictionary = session.perform({"type": "move", "direction": "R"})
	check(result.accepted and session.state.boxes.box_2 == Vector3i(3, 2, 1), "falling crate stops on lower crate")
	check(result.events.any(func(e: Dictionary) -> bool: return e.type == "entity_fell"), "settled fall emits presentation event")
	var crush: Dictionary = data.duplicate(true)
	crush.actors[0].position = [3, 2, 0]
	session.configure(crush)
	# 用事务边界制造来自高处的落物，玩家走到落点下；不在运行时依赖物理碰撞。
	session.state.boxes.box_2 = Vector3i(3, 3, 2)
	result = session.perform({"type": "move", "direction": "D"})
	check(result.accepted and session.state.failed and result.events.any(func(e: Dictionary) -> bool: return e.get("reason") == "crushed"), "falling crate hitting actor fails transaction")

func _resume(data: Dictionary) -> void:
	var Store = load("res://scripts/services/campaign_store.gd")
	var directory: String = ProjectSettings.globalize_path("res://../.dev-logs/height_save_%d" % Time.get_ticks_usec())
	var store: RefCounted = Store.new(directory)
	check(store.load_all().ok, "isolated persistence namespace loads")
	store.entries[0].id = data.id
	store.entries[0].definition = data
	var session := Session.new()
	session.configure(data)
	for command: Dictionary in witness().slice(0, 3):
		session.perform(command)
	check(store.save_session(0, session).ok, "height witness including climb and fall persists")
	var reopened: RefCounted = Store.new(directory)
	check(reopened.load_all().ok, "reopen saved documents")
	reopened.entries[0].id = data.id
	reopened.entries[0].definition = data
	var restored: Dictionary = reopened.restore_session()
	check(restored.ok, "climb witness restores with content hash verification")
	if restored.ok:
		check(Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "restored state is exact")
		check(restored.session.undo() and restored.session.state.boxes.box_2 == Vector3i(2, 2, 2), "restored undo includes full fall transaction")
	var pit: Dictionary = data.duplicate(true)
	pit.maps[0].voxels = pit.maps[0].voxels.filter(func(v: Dictionary) -> bool: return v.position != [3, 2, -1])
	store.entries[0].definition = pit
	session.configure(pit)
	for command: Dictionary in witness().slice(0, 3):
		session.perform(command)
	check(session.state.failed and store.save_session(0, session).ok, "failed height transaction can be saved")
	var failed_restore: Dictionary = store.restore_session()
	check(failed_restore.ok and failed_restore.session.state.failed, "saved failure does not resume as ordinary play")
	if failed_restore.ok:
		check(failed_restore.session.undo() and not failed_restore.session.state.failed, "saved failure undo returns to safe state")

static func fixture() -> Dictionary:
	var data: Dictionary = Loader.load_file("res://data/levels/c01_01.json").definition
	data.id = "height_demo"
	data.title = "高台回收 · 高度演示"
	data.required_features = ["voxel_grid", "voxel_height"]
	var voxels: Array = []
	for y: int in range(6):
		for x: int in range(7):
			voxels.append({"position": [x, y, -1], "kind": "stone"})
	for x: int in [1, 2]:
		for h: int in [0, 1]:
			voxels.append({"position": [x, 2, h], "kind": "stone"})
	data.maps = [{"id": "main", "bounds": {"width": 7, "depth": 6, "min_h": -1, "height": 6}, "voxels": voxels}]
	data.actors[0].position = [0, 3, 0]
	data.boxes = [{"id": "box_1", "map_id": "main", "position": [1, 3, 0], "tag": "neutral", "weight": 1, "handles": []}, {"id": "box_2", "map_id": "main", "position": [2, 2, 2], "tag": "neutral", "weight": 1, "handles": []}]
	data.goals = [{"id": "goal_1", "map_id": "main", "position": [3, 3, 0], "accept_tag": "neutral"}, {"id": "goal_2", "map_id": "main", "position": [3, 2, 0], "accept_tag": "neutral"}]
	data.metadata = {"lesson": "先借箱子登上高台，把高箱推落归位，再回收垫脚箱。台地自动攀上，E爬箱；方向键走路或推箱。", "hints": ["垫脚箱暂时不要推走。", "站在箱顶，再攀上左上方高台。", "推落高箱后，从左侧落地，回收垫脚箱。"]}
	return data

static func witness() -> Array[Dictionary]:
	return [{"type": "climb", "direction": "R"}, {"type": "climb", "direction": "U"}, {"type": "move", "direction": "R"}, {"type": "move", "direction": "L"}, {"type": "move", "direction": "L"}, {"type": "move", "direction": "D"}, {"type": "move", "direction": "R"}, {"type": "move", "direction": "R"}]

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("HEIGHT FAIL: " + message)
