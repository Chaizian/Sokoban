extends RefCounted
## 只读写受限JSON；草稿和可玩关卡隔离，失败保留上次有效备份。
const Loader = preload("res://scripts/core/level_loader.gd")
const Document = preload("res://scripts/editor/editor_document.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var directory: String

func _init(path: String = "user://custom_levels") -> void:
	directory = ProjectSettings.globalize_path(path)

func save_draft(data: Dictionary) -> Dictionary:
	var checked: Dictionary = Document.new().load_draft(data)
	if not checked.ok:
		return {"ok": false, "error": "草稿结构或数量超限，未保存：" + "\n".join(PackedStringArray(checked.errors))}
	return _write(directory.path_join("draft.json"), data)

func load_draft() -> Dictionary:
	var path: String = directory.path_join("draft.json")
	for candidate: String in [path, path + ".bak"]:
		var data: Dictionary = _read(candidate)
		if not data.is_empty() and Document.new().load_draft(data).ok:
			return {"ok": true, "definition": data, "recovered": candidate != path, "error": ""}
	return {"ok": false, "error": "草稿及备份无法读取或结构无效。"}

func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > Loader.MAX_BYTES: return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK: return {}
	var data: Variant = parser.data
	return data if data is Dictionary else {}

func delete_level(id: String) -> Dictionary:
	var expression := RegEx.new()
	expression.compile("^[a-z0-9_-]{1,64}$")
	if expression.search(id) == null:
		return {"ok": false, "error": "关卡ID无效。"}
	var source: String = directory.path_join("levels").path_join(id + ".json")
	var trash: String = directory.path_join("trash")
	if not FileAccess.file_exists(source):
		return {"ok": false, "error": "关卡已不存在，请刷新列表。"}
	var error: Error = DirAccess.make_dir_recursive_absolute(trash)
	if error == OK:
		error = DirAccess.rename_absolute(source, trash.path_join(id + "_%d.json" % Time.get_ticks_usec()))
	return {"ok": error == OK, "error": "" if error == OK else "删除失败，原关卡仍保留。"}

func save_level(data: Dictionary) -> Dictionary:
	var checked: Dictionary = Loader.validate(data)
	if not checked.ok:
		return {"ok": false, "error": "\n".join(PackedStringArray(checked.errors))}
	return _write(directory.path_join("levels").path_join(checked.definition.id + ".json"), checked.definition)

func list_levels() -> Dictionary:
	var result: Array[Dictionary] = []
	var errors: Array[String] = []
	var path: String = directory.path_join("levels")
	if not DirAccess.dir_exists_absolute(path):
		return {"ok": true, "entries": result, "errors": errors}
	var dir := DirAccess.open(path)
	if dir == null:
		return {"ok": false, "entries": result, "errors": ["无法读取自定义关卡目录。"]}
	var files: PackedStringArray = dir.get_files()
	files.sort()
	for filename: String in files:
		if filename.ends_with(".json"):
			var loaded: Dictionary = Loader.load_file(path.path_join(filename))
			if not loaded.ok and FileAccess.file_exists(path.path_join(filename) + ".bak"):
				loaded = Loader.load_file(path.path_join(filename) + ".bak")
				if loaded.ok: errors.append(filename + "：主文件损坏，已读取有效备份。")
			if loaded.ok:
				if filename != str(loaded.definition.id) + ".json":
					errors.append(filename + "：ID与文件名不匹配，未载入，原文件保留。")
				else:
					result.append(loaded.definition)
			else:
				errors.append(filename + "：" + "\n".join(PackedStringArray(loaded.errors)))
	return {"ok": errors.is_empty(), "entries": result, "errors": errors}

func export_level(path: String, data: Dictionary) -> Dictionary:
	var checked: Dictionary = Loader.validate(data)
	if not checked.ok:
		return {"ok": false, "error": "请先通过结构校验。"}
	return _write(path, checked.definition)

func best_label(definition: Dictionary) -> String:
	var hash: String = Codec.content_hash(definition)
	var data: Dictionary = _read(_score_path(definition.id, hash))
	if not _score_valid(data, definition.id, hash): return ""
	return "最佳%d动作 / %d推动" % [data.best_actions, data.best_pushes]

func record_completion(session: RefCounted) -> Dictionary:
	if not session.state.completed:
		return {"ok": false, "error": "自定义关卡尚未完成。"}
	var checked: Dictionary = Loader.validate(session.definition)
	if not checked.ok: return {"ok": false, "error": "关卡结构已失效。"}
	var replay := Session.new()
	replay.configure(checked.definition)
	for command: Dictionary in session.commands:
		if not replay.perform(command).accepted: return {"ok": false, "error": "成绩命令见证无效。"}
	if not replay.state.completed or Rules.fingerprint(replay.state) != Rules.fingerprint(session.state):
		return {"ok": false, "error": "成绩重放结果不一致。"}
	var hash: String = Codec.content_hash(checked.definition)
	var path: String = _score_path(checked.definition.id, hash)
	var previous: Dictionary = _read(path)
	var data: Dictionary = {"schema_version": 1, "rules_version": 2, "source": "custom", "level_id": checked.definition.id, "level_hash": hash, "used_hint": session.used_hint}
	for counter: String in ["actions", "moves", "pushes"]:
		var state_key: String = {"actions": "action_count", "moves": "move_count", "pushes": "push_count"}[counter]
		data["latest_" + counter] = session.state[state_key]
		data["best_" + counter] = mini(int(previous["best_" + counter]), int(session.state[state_key])) if _score_valid(previous, checked.definition.id, hash) else int(session.state[state_key])
	return _write(path, data)

func _score_path(id: String, hash: String) -> String:
	return directory.path_join("scores").path_join((id + ":" + hash).sha256_text() + ".json")

func _score_valid(data: Dictionary, id: String, hash: String) -> bool:
	if data.size() != 12 or data.get("schema_version") != 1 or data.get("rules_version") != 2 or data.get("source") != "custom" or data.get("level_id") != id or data.get("level_hash") != hash or not data.get("used_hint") is bool: return false
	for prefix: String in ["best_", "latest_"]:
		for counter: String in ["actions", "moves", "pushes"]:
			var value: Variant = data.get(prefix + counter)
			if not (value is int or value is float) or not is_finite(float(value)) or value != floor(value) or value < 0 or value > Session.MAX_HISTORY: return false
		if data[prefix + "actions"] < 1 or data[prefix + "moves"] > data[prefix + "actions"] or data[prefix + "pushes"] > data[prefix + "moves"]: return false
	for counter: String in ["actions", "moves", "pushes"]:
		if data["best_" + counter] > data["latest_" + counter]: return false
	return true

func _write(path: String, data: Dictionary) -> Dictionary:
	var encoded: String = JSON.stringify(data, "  ") + "\n"
	if encoded.to_utf8_buffer().size() > Loader.MAX_BYTES:
		return {"ok": false, "error": "文件超过1MiB。"}
	var error: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return {"ok": false, "error": "无法创建保存目录：" + error_string(error)}
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "无法打开临时文件。"}
	file.store_string(encoded)
	file.flush()
	error = file.get_error()
	file.close()
	if error != OK:
		return {"ok": false, "error": "写入失败：" + error_string(error)}
	if FileAccess.file_exists(path):
		var old: Dictionary = _read(path)
		if (old.get("schema_version") is int or old.get("schema_version") is float) and old.get("schema_version", 0) > data.schema_version:
			return {"ok": false, "error": "文件来自更高版本，拒绝覆盖。"}
		if (old.get("rules_version") is int or old.get("rules_version") is float) and old.get("rules_version", 0) > 2:
			return {"ok": false, "error": "文件来自更高规则版本，拒绝覆盖。"}
		if old.has("ruleset") and old.ruleset != "sokoban":
			return {"ok": false, "error": "文件使用其他规则集，拒绝覆盖。"}
		var valid: bool = _score_valid(old, data.level_id, data.level_hash) if data.get("source") == "custom" else (Document.new().load_draft(old).ok if path.get_file() == "draft.json" else Loader.validate(old).ok)
		var backup: String = path + ".bak" if valid else path + ".invalid_%d" % Time.get_ticks_usec()
		error = DirAccess.copy_absolute(path, backup)
		if error != OK:
			return {"ok": false, "error": "无法保留上次备份。"}
	error = DirAccess.rename_absolute(path + ".tmp", path)
	return {"ok": error == OK, "error": "" if error == OK else "替换文件失败，原文件/备份仍保留：" + error_string(error)}
