extends SceneTree
## 两个独立Godot进程共用显式测试目录；不读写正常玩家存档。
const Loader = preload("res://scripts/core/level_loader.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["write", "read"]:
		printerr("collapse_process_resume: write|read <isolated_directory>")
		quit(2)
		return
	var store := Store.new(args[1])
	var ok: bool = store.load_all().ok
	var data: Dictionary = Loader.load_file("res://data/demos/collapse_demo.json").definition
	store.entries[0].id = data.id
	store.entries[0].definition = data
	if args[0] == "write":
		var session := Session.new()
		session.configure(data)
		for command: Dictionary in [{"type": "wall_bomb", "direction": "R"}]:
			ok = session.perform(command).accepted and ok
		ok = store.save_session(0, session).ok and ok
	else:
		var restored: Dictionary = store.restore_session()
		ok = restored.ok and ok
		if restored.ok:
			var expected := Session.new()
			expected.configure(data)
			for command: Dictionary in [{"type": "wall_bomb", "direction": "R"}]:
				expected.perform(command)
			ok = Rules.fingerprint(restored.session.state) == Rules.fingerprint(expected.state) and ok
			ok = restored.session.undo() and ok
			ok = restored.session.state.boxes.box_1 == Vector3i(2, 2, 1) and ok
	print("COLLAPSE_PROCESS_%s: %s" % [args[0].to_upper(), "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
