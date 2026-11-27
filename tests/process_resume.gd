extends SceneTree

const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")

func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() != 2 or arguments[0] not in ["write", "read"]:
		printerr("Usage: -- write|read <isolated-directory>")
		quit(2)
		return
	var store := Store.new(arguments[1])
	if not store.load_all().ok:
		quit(1)
		return
	var ok: bool = false
	if arguments[0] == "write":
		var session := Session.new()
		session.configure(store.entries[0].definition)
		ok = session.perform({"type": "move", "direction": "U"}).accepted and store.save_session(0, session).ok
	else:
		var result: Dictionary = store.restore_session()
		if result.ok:
			ok = result.session.state.move_count == 1 and result.session.state.actors[result.session.state.active_actor_id] == Vector3i(2, 5, 0)
			ok = ok and result.session.undo() and result.session.state.move_count == 0
	print("PROCESS_RESUME %s: %s" % [arguments[0], "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
