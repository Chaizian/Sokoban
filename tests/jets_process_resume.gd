extends SceneTree
## 两个独立Godot进程共用显式测试目录；不读写正常玩家存档。
const Loader = preload("res://scripts/core/level_loader.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["write", "read"]:
		printerr("jets_process_resume: write|read <isolated_directory>")
		quit(2)
		return
	var store := Store.new(args[1])
	var ok: bool = store.load_all().ok
	var loaded: Dictionary = Loader.load_file("res://data/demos/jets_demo.json")
	if not loaded.ok:
		printerr("JETS_PROCESS: invalid demo data")
		quit(1)
		return
	var data: Dictionary = loaded.definition
	store.entries[0].id = data.id
	store.entries[0].definition = data
	if args[0] == "write":
		var session := Session.new()
		session.configure(data)
		for command: Dictionary in [{"type": "move", "direction": "D"}, {"type": "move", "direction": "L"}, {"type": "move", "direction": "U"}]:
			ok = session.perform(command).accepted and ok
		ok = store.save_session(0, session).ok and ok
	else:
		var restored: Dictionary = store.restore_session()
		ok = restored.ok and ok
		if restored.ok:
			var expected := Session.new()
			expected.configure(data)
			for command: Dictionary in [{"type": "move", "direction": "D"}, {"type": "move", "direction": "L"}, {"type": "move", "direction": "U"}]:
				expected.perform(command)
			ok = Rules.fingerprint(restored.session.state) == Rules.fingerprint(expected.state) and ok
			ok = restored.session.state.failed and ok
			expected.undo()
			ok = restored.session.undo() and ok
			ok = restored.session.state.rocks.rock_1 == Vector3i(5, 1, 0) and ok
			ok = Rules.fingerprint(restored.session.state) == Rules.fingerprint(expected.state) and ok
	print("JETS_PROCESS_%s: %s" % [args[0].to_upper(), "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
