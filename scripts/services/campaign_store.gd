class_name CampaignStore
extends RefCounted

const RestoreTask = preload("res://scripts/services/restore_job.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const COUNTERS: Array[String] = ["action_count", "move_count", "push_count", "pull_count", "item_use_count"]
const MAX_BYTES: int = 4 * 1024 * 1024
var entries: Array[Dictionary] = []
var settings: Dictionary = {"schema_version": 2, "sfx_volume": 1.0, "window_size": "auto", "free_select": false, "reduce_motion": false, "window_mode": "windowed", "master_volume": 1.0}
var profile: Dictionary = {"schema_version": 2, "completed": []}
var last_warning: String = ""
var _directory: String
var _catalog_path: String
var _resume: Dictionary = {}
## 读取拒绝的槽仍须保护覆盖；不改变原文件/备份策略。
var _resume_load_error: String = ""
var _pending: Dictionary = {}
## 仅缓存由公共规则重放得到的状态，绝不信任调用方提供的局面。
## 自动保存复用公共前缀；读盘恢复仍从头校验整个命令见证。
var _save_replay: RefCounted
var _save_replay_key: String = ""
## 仅供菜单使用的派生摘要，不保留/返回可变Session；内容或关卡变化后重新公共重放。
var _resume_summary_key: String = ""
var _resume_summary_cache: Dictionary = {}
## 控制器安装弱引用屏障，避免服务层其他同步入口与后台槽写入并发。
var _background_guard: WeakRef

func _await_background() -> void:
	if _background_guard != null:
		var coordinator: RefCounted = _background_guard.get_ref()
		if coordinator != null: coordinator.finish()

func _init(directory: String = "user://", catalog_path: String = "res://data/levels/catalog.json") -> void:
	_directory = ProjectSettings.globalize_path(directory)
	_catalog_path = catalog_path

func load_all(validate_resume: bool = true) -> Dictionary:
	_await_background()
	_save_replay = null
	_save_replay_key = ""
	_resume_summary_key = ""
	_resume_summary_cache = {}
	last_warning = ""
	_resume = {}
	_resume_load_error = ""
	var errors: Array[String] = []
	var mkdir_error: Error = DirAccess.make_dir_recursive_absolute(_directory)
	if mkdir_error != OK:
		errors.append("无法创建存档目录：%s" % error_string(mkdir_error))
	entries.clear()
	var catalog: Dictionary = _read_json(_catalog_path)
	if not catalog.ok or catalog.data.get("schema_version") != 2 or not catalog.data.get("chapters") is Array:
		errors.append("关卡目录无效")
	else:
		var ids: Dictionary = {}
		for chapter: Variant in catalog.data.chapters:
			if not chapter is Dictionary or not chapter.get("levels") is Array or not chapter.get("id") is String or str(chapter.get("id", "")).is_empty() or not chapter.get("title") is String or str(chapter.get("title", "")).is_empty() or ids.has(chapter.get("id")):
				errors.append("章节无效")
				continue
			ids[chapter.id] = true
			var chapter_number: int = 0
			for raw: Variant in chapter.levels:
				if not raw is Dictionary or not raw.get("id") is String or not raw.get("path") is String or not raw.get("requires") is Array:
					errors.append("目录条目无效")
					continue
				var path: String = raw.path
				if not path.begins_with("res://data/levels/") or ".." in path or ids.has(raw.id):
					errors.append("目录路径或重复ID无效")
					continue
				var loaded: Dictionary = Loader.load_file(path)
				if not loaded.ok or loaded.definition.get("id") != raw.id:
					errors.append("关卡校验失败：" + path)
					continue
				ids[raw.id] = true
				chapter_number += 1
				entries.append({"id": raw.id, "title": loaded.definition.title, "path": path, "definition": loaded.definition, "requires": raw.requires.duplicate(), "chapter_id": chapter.id, "chapter_title": chapter.title, "chapter_number": chapter_number})
		var reachable: Dictionary = {}
		for pass_index: int in range(entries.size()):
			for entry: Dictionary in entries:
				var ready: bool = true
				for requirement: Variant in entry.requires:
					if not requirement is String or not reachable.has(requirement):
						ready = false
				if ready:
					reachable[entry.id] = true
		if reachable.size() != entries.size():
			errors.append("目录依赖悬空或成环")
	if not errors.is_empty():
		entries.clear()
	for name: String in ["settings", "profile", "resume"]:
		var loaded: Dictionary = _read_local(name)
		if loaded.ok:
			if name == "settings":
				settings = loaded.data
			elif name == "profile":
				profile = loaded.data
			else:
				_resume = loaded.data
		elif loaded.error != "missing" or (name == "resume" and FileAccess.file_exists(_directory.path_join("resume.json.bak"))):
			if name == "resume": _resume_load_error = loaded.error if loaded.error != "missing" else "恢复槽备份无效"
			var label: String = {"settings":"设置", "profile":"关卡进度", "resume":"继续记录"}[name]
			var detail: String = _resume_load_error if name == "resume" else str(loaded.error)
			last_warning += label + "：" + detail + "，使用默认值。\n"
	# 旧关卡成绩的资格由查询时判定；版本差异不是玩家需要处理的读取错误。
	if validate_resume and not _resume.is_empty() and not _resume.get("empty", false) and not resume_summary().ok:
		last_warning += "恢复局面无效，请重新开始。\n"
	return {"ok": errors.is_empty(), "errors": errors}

func chapter_indices(chapter_id: String) -> Array[int]:
	var result: Array[int] = []
	for index: int in range(entries.size()):
		if entries[index].chapter_id == chapter_id:
			result.append(index)
	return result

func is_chapter_end(index: int) -> bool:
	return _valid_index(index) and (index == entries.size() - 1 or entries[index + 1].chapter_id != entries[index].chapter_id)

func is_unlocked(index: int) -> bool:
	if not _valid_index(index):
		return false
	if settings.free_select:
		return true
	for id: String in entries[index].requires:
		var found: bool = false
		for record: Dictionary in profile.completed:
			if record.source == "builtin" and record.level_id == id and record.ever_completed and _record_is_current(record):
				found = true
		if not found:
			return false
	return true

func _record_is_current(record: Dictionary) -> bool:
	for entry: Dictionary in entries:
		if entry.id == record.level_id:
			return record.level_hash == content_hash(entry.definition)
	return false

func first_unfinished() -> int:
	for index: int in range(entries.size()):
		if is_unlocked(index) and not is_completed(index):
			return index
	return -1

func is_completed(index: int) -> bool:
	return not _current_record(index).is_empty()

func best_label(index: int) -> String:
	var record: Dictionary = _current_record(index)
	if record.is_empty():
		return ""
	return "最佳：%d步 / %d推" % [record.best_moves, record.best_pushes]

func has_resume() -> bool:
	return resume_summary().ok

## 只报告存在性和已有证明；绝不为菜单构造Session或公共重放。
func resume_presence() -> Dictionary:
	_await_background()
	var result: Dictionary = {"exists": false, "index": -1, "status": "absent", "error": ""}
	if _valid_document("resume", _resume) and _resume.get("empty", false):
		return result
	if _resume.is_empty() and _resume_load_error.is_empty():
		return result
	result.exists = true
	result.status = "invalid"
	result.error = _resume_load_error if _resume.is_empty() else "没有有效恢复槽"
	for candidate: int in range(entries.size()):
		if entries[candidate].id == _resume.get("level_id", ""): result.index = candidate
	if not _valid_document("resume", _resume) or JSON.stringify(_resume).to_utf8_buffer().size() > MAX_BYTES:
		return result
	if result.index < 0 or content_hash(entries[result.index].definition) != _resume.level_hash:
		result.error = "恢复关卡内容已改变"
		return result
	result.status = "unverified"
	result.error = ""
	if _restore_identity() == _resume_summary_key and not _resume_summary_cache.is_empty():
		result.status = "valid" if _resume_summary_cache.ok else "invalid"
		result.error = str(_resume_summary_cache.get("error", ""))
	return result

func resume_summary() -> Dictionary:
	_await_background()
	var index: int = -1
	var level_id: String = str(_resume.get("level_id", ""))
	for candidate: int in range(entries.size()):
		if entries[candidate].id == level_id: index = candidate; break
	var level_hash: String = content_hash(entries[index].definition) if index >= 0 else "missing"
	# 序列化摘要仍核对完整命令/计数，不能只以末步或历史长度判断相同。
	var key: String = JSON.stringify(_resume).sha256_text() + ":" + str(index) + ":" + level_hash
	if key != _resume_summary_key:
		var replay: Dictionary = _replay(_resume, false)
		_resume_summary_cache = {"ok":replay.ok, "error":str(replay.get("error", ""))}
		if replay.ok: _resume_summary_cache.index = replay.index
		_resume_summary_key = key
	return _resume_summary_cache.duplicate(true)

func save_session(index: int, session: RefCounted) -> Dictionary:
	_await_background()
	if not _matches(index, session):
		return _failure("关卡与会话不匹配")
	if session.state.completed:
		return clear_resume()
	var data: Dictionary = _session_data(index, session)
	var replay: Dictionary = _verify_save_incrementally(index, data)
	if not replay.ok:
		return replay
	_resume = data
	return _write("resume", _resume)

func restore_session() -> Dictionary:
	_await_background()
	return _replay(_resume, false)

func _verify_save_incrementally(index: int, data: Dictionary) -> Dictionary:
	if not _valid_document("resume", data):
		return _failure("没有有效恢复槽")
	var identity: String = data.level_id + ":" + data.level_hash
	if _save_replay == null or identity != _save_replay_key:
		_save_replay = Session.new()
		_save_replay.configure(entries[index].definition)
		_save_replay_key = identity
	var common: int = 0
	var limit: int = mini(_save_replay.commands.size(), data.commands.size())
	while common < limit and _save_replay.commands[common] == data.commands[common]:
		common += 1
	# 撤销、重开及分叉均退回最后一个公共状态，再只验证新后缀。
	while _save_replay.commands.size() > common:
		_save_replay.undo()
	for offset: int in range(common, data.commands.size()):
		if _save_replay.state.completed or not _save_replay.perform(data.commands[offset]).accepted:
			return _failure("恢复命令无效或提前完成")
	if _save_replay.state.completed or Rules.fingerprint(_save_replay.state) != data.final_state_hash:
		return _failure("恢复状态校验失败")
	for key: String in COUNTERS:
		if _save_replay.state[key] != data[key]:
			return _failure("恢复计数不一致")
	return {"ok": true, "error": ""}

func clear_resume() -> Dictionary:
	_await_background()
	# 空对象是明确的空槽标记；同样原子保存，防止旧备份复活已结算局面。
	_save_replay = null
	_save_replay_key = ""
	_resume_load_error = ""
	_resume = {"schema_version": 3, "empty": true}
	return _write("resume", _resume)

func record_complete(index: int, session: RefCounted) -> Dictionary:
	_await_background()
	if not _matches(index, session) or not session.state.completed:
		return _failure("会话尚未完成或关卡不匹配")
	var data: Dictionary = _session_data(index, session)
	var checked: Dictionary = _replay(data, true)
	if not checked.ok:
		return checked
	var record: Dictionary = _current_record(index)
	if record.is_empty():
		record = {"source": "builtin", "level_id": entries[index].id, "level_hash": data.level_hash, "ever_completed": true, "best_actions": data.action_count, "best_moves": data.move_count, "best_pushes": data.push_count}
		profile.completed.append(record)
	record.best_actions = mini(int(record.best_actions), int(data.action_count))
	record.best_moves = mini(int(record.best_moves), int(data.move_count))
	record.best_pushes = mini(int(record.best_pushes), int(data.push_count))
	var latest: Dictionary = {"used_hint": session.used_hint, "completed_at": Time.get_datetime_string_from_system(true)}
	for key: String in COUNTERS:
		latest[key] = data[key]
	record.latest_run = latest
	var saved: Dictionary = _write("profile", profile)
	if not saved.ok:
		return saved
	return clear_resume()

func save_settings(values: Dictionary) -> Dictionary:
	_await_background()
	var next: Dictionary = settings.duplicate(true)
	for key: Variant in values:
		if key == "schema_version" or not next.has(key):
			return _failure("未知设置字段")
		next[key] = values[key]
	if not _valid_document("settings", next):
		return _failure("设置值无效")
	settings = next
	return _write("settings", settings)

func content_hash(definition: Dictionary) -> String:
	return Codec.content_hash(definition)

func _canonical(value: Variant) -> String:
	return Codec.canonical(value)

func _session_data(index: int, session: RefCounted) -> Dictionary:
	var data: Dictionary = {"schema_version": 3, "source": "builtin", "level_id": entries[index].id, "level_hash": content_hash(session.definition), "rules_version": 2, "commands": session.commands.duplicate(true), "final_state_hash": Rules.fingerprint(session.state), "used_hint": session.used_hint}
	for key: String in COUNTERS:
		data[key] = session.state[key]
	return data

## 先完成后台写入屏障，任务只持有独立纯数据快照。
func begin_restore() -> RefCounted:
	_await_background()
	return _new_restore_job(_resume, false)

func is_restore_current(job: RefCounted) -> bool:
	_await_background()
	return job is RestoreTask and job.owner_ref.get_ref() == self and job.identity == _restore_identity()

func _restore_identity() -> String:
	var index: int = -1
	for candidate: int in range(entries.size()):
		if entries[candidate].id == _resume.get("level_id", ""): index = candidate
	var level_hash: String = content_hash(entries[index].definition) if index >= 0 else "missing"
	return JSON.stringify(_resume).sha256_text() + ":" + str(index) + ":" + level_hash

func _new_restore_job(data: Dictionary, completed: bool) -> RefCounted:
	return RestoreTask.new(data, entries, func(snapshot: Dictionary) -> bool: return _valid_document("resume", snapshot), completed, weakref(self), _restore_identity(), MAX_BYTES)

func _replay(data: Dictionary, completed: bool) -> Dictionary:
	var job: RefCounted = _new_restore_job(data, completed)
	while not job.done:
		job.step(64, 0)
	return job.result

func _valid_index(index: int) -> bool:
	return index >= 0 and index < entries.size()

func _matches(index: int, session: RefCounted) -> bool:
	return _valid_index(index) and session.definition.get("id") == entries[index].id and content_hash(session.definition) == content_hash(entries[index].definition)

func _current_record(index: int) -> Dictionary:
	if _valid_index(index):
		for record: Dictionary in profile.completed:
			if record.source == "builtin" and record.level_id == entries[index].id and record.level_hash == content_hash(entries[index].definition) and record.ever_completed:
				return record
	return {}

func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}

func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "data": {}, "error": "missing" if not FileAccess.file_exists(path) else "读取失败"}
	if file.get_length() > MAX_BYTES:
		return {"ok": false, "data": {}, "error": "文件超限"}
	var text: String = file.get_as_text()
	var read_error: Error = file.get_error()
	file.close()
	var parser := JSON.new()
	if read_error not in [OK, ERR_FILE_EOF] or parser.parse(text) != OK or not parser.data is Dictionary:
		return {"ok": false, "data": {}, "error": "文件损坏"}
	return {"ok": true, "data": parser.data, "error": "", "text": text}

func _read_local(name: String) -> Dictionary:
	var path: String = _directory.path_join(name + ".json")
	var main: Dictionary = _read_json(path)
	if main.ok and _future(name, main.data):
		return {"ok": false, "data": {}, "error": "未来版本，禁止覆盖"}
	if name == "resume" and main.ok and main.data.get("schema_version") == 2:
		return {"ok": false, "data": {}, "error": "旧规则不可恢复；保存新槽时将保留旧文件"}
	if name == "settings" and main.ok and _settings_v1(main.data): main.data = _upgrade_settings(main.data)
	if main.ok and _valid_document(name, main.data):
		return main
	var backup: Dictionary = _read_json(path + ".bak")
	if backup.ok and _future(name, backup.data):
		return {"ok": false, "data": {}, "error": "未来版本备份，禁止覆盖"}
	if name == "resume" and backup.ok and backup.data.get("schema_version") == 2:
		return {"ok": false, "data": {}, "error": "旧规则不可恢复；保存新槽时将保留旧备份"}
	if name == "settings" and backup.ok and _settings_v1(backup.data): backup.data = _upgrade_settings(backup.data)
	if backup.ok and _valid_document(name, backup.data):
		last_warning += str({"settings":"设置", "profile":"关卡进度", "resume":"继续记录"}[name]) + "主文件损坏，已读取备份。\n"
		return backup
	if main.ok:
		main.ok = false
		main.error = "文件结构无效"
	return main

func _gain(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= 0 and value <= 1

func _settings_values(data: Dictionary) -> bool:
	return data.free_select is bool and data.reduce_motion is bool and data.window_mode in ["windowed","fullscreen"] and _gain(data.master_volume)

func _settings_v1(data: Dictionary) -> bool:
	return data.get("schema_version")==1 and _keys(data,["schema_version","free_select","reduce_motion","window_mode","master_volume"]) and _settings_values(data)

func _upgrade_settings(data: Dictionary) -> Dictionary:
	var next: Dictionary = data.duplicate(true)
	next.schema_version=2
	next.sfx_volume=1.0
	next.window_size="auto"
	return next

func _version(name: String) -> int:
	return 2 if name == "settings" else (3 if name == "resume" else 2)

func _future(name: String, data: Dictionary) -> bool:
	var version: Variant = data.get("schema_version")
	return (version is float or version is int) and version > _version(name)

func _keys(data: Dictionary, keys: Array) -> bool:
	return data.size() == keys.size() and keys.all(func(key: Variant) -> bool: return data.has(key))

func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floor(value) and value >= 0 and value <= Session.MAX_HISTORY

func _valid_document(name: String, data: Dictionary) -> bool:
	if data.get("schema_version") != _version(name):
		return false
	if name == "settings":
		return _keys(data, ["schema_version", "free_select", "reduce_motion", "window_mode", "master_volume", "sfx_volume", "window_size"]) and _settings_values(data) and data.window_size in ["auto","960x540","1280x720","1600x900","1920x1080"] and _gain(data.sfx_volume)
	if name == "resume":
		if _keys(data, ["schema_version", "empty"]) and data.empty == true:
			return data.empty is bool
		var keys: Array = ["schema_version", "source", "level_id", "level_hash", "rules_version", "commands", "final_state_hash", "used_hint"]
		keys.append_array(COUNTERS)
		if not _keys(data, keys) or data.source != "builtin" or not data.level_id is String or not _hash(data.level_hash) or not _hash(data.final_state_hash) or data.rules_version != 2 or not data.used_hint is bool or not data.commands is Array or data.commands.size() > Session.MAX_HISTORY:
			return false
		for key: String in COUNTERS:
			if not _number(data[key]):
				return false
		for command: Variant in data.commands:
			if command is Dictionary and command.size() == 2 and command.get("type") == "operate" and command.get("station_id") is String: continue
			if command is Dictionary and command == {"type": "power_push"}: continue
			if not command is Dictionary or not _keys(command, ["type", "direction"]) or command.type not in ["move", "climb", "wall_bomb", "spring", "glue", "magnet"] or command.direction not in ["U", "D", "L", "R"]:
				return false
		return true
	if not _keys(data, ["schema_version", "completed"]) or not data.completed is Array or data.completed.size() > 10000:
		return false
	var seen: Dictionary = {}
	for raw: Variant in data.completed:
		if not raw is Dictionary or not _keys(raw, ["source", "level_id", "level_hash", "ever_completed", "best_actions", "best_moves", "best_pushes", "latest_run"]):
			return false
		if raw.source != "builtin" or not raw.level_id is String or not _hash(raw.level_hash) or not raw.ever_completed is bool or not raw.ever_completed:
			return false
		var identity: String = raw.level_id + ":" + raw.level_hash
		if seen.has(identity):
			return false
		seen[identity] = true
		for key: String in ["best_actions", "best_moves", "best_pushes"]:
			if not _number(raw[key]):
				return false
		var keys: Array = ["used_hint", "completed_at"]
		keys.append_array(COUNTERS)
		if not raw.latest_run is Dictionary or not _keys(raw.latest_run, keys) or not raw.latest_run.used_hint is bool or not raw.latest_run.completed_at is String:
			return false
		for key: String in COUNTERS:
			if not _number(raw.latest_run[key]):
				return false
	return true

func _hash(value: Variant) -> bool:
	if not value is String or value.length() != 64:
		return false
	for character: String in value:
		if character not in "0123456789abcdef":
			return false
	return true

func _write(name: String, data: Dictionary) -> Dictionary:
	_await_background()
	if not _valid_document(name, data):
		return _failure("拒绝保存无效数据")
	_pending[name] = data.duplicate(true)
	return flush_pending()

func has_pending() -> bool:
	return not _pending.is_empty()

func flush_pending() -> Dictionary:
	_await_background()
	var resume_pending: bool = _pending.has("resume")
	var failures: Array[String] = []
	# 进度、设置和恢复槽各自保留脏快照，不能因当前会话撤销而丢失。
	for name: String in ["profile", "settings", "resume"]:
		if not _pending.has(name):
			continue
		var result: Dictionary = _write_file(name, _pending[name])
		if result.ok:
			# 后台失败后只移交脏快照；重试成功时恢复槽内存也必须与磁盘同步。
			if name == "resume": _resume = _pending[name].duplicate(true)
			_pending.erase(name)
		else:
			failures.append(name + "：" + result.error)
	if failures.is_empty() and resume_pending and _background_guard != null:
		var coordinator: RefCounted = _background_guard.get_ref()
		if coordinator != null: coordinator.acknowledge_sync_save()
	return {"ok": failures.is_empty(), "error": "\n".join(failures)}

func _write_file(name: String, data: Dictionary) -> Dictionary:
	if not _valid_document(name, data):
		return _failure("拒绝保存无效数据")
	var path: String = _directory.path_join(name + ".json")
	var old: Dictionary = _read_json(path)
	var backup: Dictionary = _read_json(path + ".bak")
	if (old.ok and _future(name, old.data)) or (backup.ok and _future(name, backup.data)):
		return _failure("未来版本，禁止覆盖")
	var mkdir_error: Error = DirAccess.make_dir_recursive_absolute(_directory)
	if mkdir_error != OK:
		return _failure("创建目录失败：" + error_string(mkdir_error))
	var temp: String = path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return _failure("打开临时文件失败：" + error_string(FileAccess.get_open_error()))
	var payload: String = JSON.stringify(data)
	var stored: bool = file.store_string(payload)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	var verified: Dictionary = _read_json(temp)
	if not stored or write_error != OK or not verified.ok:
		return _failure("临时文件读写失败：" + error_string(write_error))
	if not _valid_document(name, verified.data):
		return _failure("临时文件结构校验失败：" + name)
	# 核对实际写入文本即可证明完整性，无需在主线程反复递归排序整个命令历史。
	if verified.text != payload:
		return _failure("临时文件内容校验失败：" + name)
	# 新槽覆盖前保留旧规则原始字节；同名档案不同内容时使用摘要区分。
	if name == "resume":
		for source: String in [path, path + ".bak"]:
			var legacy: Dictionary = _read_json(source)
			if legacy.ok and legacy.data.get("schema_version") == 2:
				var preserved: Dictionary = _preserve_legacy(source)
				if not preserved.ok:
					return preserved
	# 只复制结构有效的主文件，绝不以坏主文件覆盖有效备份。
	if old.ok and (_valid_document(name, old.data) or (name=="settings" and _settings_v1(old.data))):
		var copy_error: Error = DirAccess.copy_absolute(path, path + ".bak")
		if copy_error != OK:
			return _failure("备份失败：" + error_string(copy_error))
		var copied: Dictionary = _read_json(path + ".bak")
		if not copied.ok or not (_valid_document(name, copied.data) or (name=="settings" and _settings_v1(copied.data))) or copied.text != old.text:
			return _failure("备份校验失败")
	var replace_error: Error = DirAccess.rename_absolute(temp, path)
	if replace_error != OK:
		return _failure("替换存档失败，可重试：" + error_string(replace_error))
	return {"ok": true, "error": ""}

func _preserve_legacy(source: String) -> Dictionary:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(source)
	if FileAccess.get_open_error() != OK:
		return _failure("读取旧规则存档失败，禁止覆盖")
	var target: String = _directory.path_join("resume-v2.json")
	if FileAccess.file_exists(target) and FileAccess.get_file_as_bytes(target) != bytes:
		target = _directory.path_join("resume-v2-" + bytes.hex_encode().sha256_text() + ".json")
	if DirAccess.dir_exists_absolute(target):
		return _failure("旧规则存档备份路径被目录占用")
	if not FileAccess.file_exists(target):
		var result: Error = DirAccess.copy_absolute(source, target)
		if result != OK:
			return _failure("保留旧规则存档失败：" + error_string(result))
	if FileAccess.get_file_as_bytes(target) != bytes:
		return _failure("旧规则存档备份校验失败")
	return {"ok": true, "error": ""}
