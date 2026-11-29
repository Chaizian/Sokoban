extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Repository = preload("res://scripts/editor/editor_repository.gd")
const Session = preload("res://scripts/game/game_session.gd")

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["write", "read"]:
		quit(2)
		return
	var repository := Repository.new(args[1])
	var document := Document.new()
	var ok: bool = true
	if args[0] == "write":
		document.new_level(9, 7, false, false, false)
		document.set_title("跨进程未完成草稿")
		var session := Session.new()
		session.configure(document.export_definition())
		for direction: String in "DRRRRRURDDD":
			ok = session.perform({"type": "move", "direction": direction}).accepted and ok
		ok = repository.record_completion(session).ok and ok
		document.paint(Vector3i(7, 5, 0), "air")
		ok = not document.validate().ok and repository.save_draft(document.export_definition()).ok and ok
	else:
		var loaded: Dictionary = repository.load_draft()
		ok = loaded.ok
		if loaded.ok:
			ok = document.load_draft(loaded.definition).ok and not document.validate().ok and not document.is_dirty()
			ok = ok and document.export_definition().title == "跨进程未完成草稿" and document.export_definition().goals.is_empty()
			ok = ok and document.paint(Vector3i(7, 5, 0), "goal").ok and document.validate().ok
			ok = ok and not repository.best_label(document.export_definition()).is_empty()
	print("EDITOR_DRAFT_%s: %s" % [args[0].to_upper(), "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
