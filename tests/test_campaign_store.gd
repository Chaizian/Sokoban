extends SceneTree

# 独立入口；不使用正常user://，不触碰其他测试或玩家数据。
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var _failures: int = 0
var _checks: int = 0
var _root: String

func _initialize() -> void:
	_root = ProjectSettings.globalize_path("res://../.dev-logs/campaign_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_run()
	print("CampaignStore: %d checks, %d failures; fixtures: %s" % [_checks, _failures, _root])
	quit(0 if _failures == 0 else 1)

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)

func _fresh(name: String) -> RefCounted:
	var path: String = _root.path_join(name)
	var store := _fixture_store(path)
	_check(not DirAccess.dir_exists_absolute(path), "构造函数不创建目录")
	_check(store.load_all().ok, "加载目录与新存档")
	return store

func _session(store: RefCounted, index: int) -> RefCounted:
	var session := Session.new()
	session.configure(store.entries[index].definition)
	return session

func _perform(session: RefCounted, directions: String) -> void:
	for direction: String in directions.to_upper():
		_check(session.perform({"type": "move", "direction": direction}).accepted, "见证动作成功：" + direction)

func _witness(store: RefCounted, index: int) -> String:
	var report: Dictionary = _read_fixture("res://docs/chapter01/solver-report.json")
	return str(report[store.entries[index].id].solution).to_upper()

func _finish(store: RefCounted, session: RefCounted, index: int) -> void:
	var used_hint: bool = session.used_hint
	session.restart()
	session.used_hint = used_hint
	_perform(session, _witness(store, index))

func _put(path: String, data: Variant) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "测试样本可写")
	if file != null:
		file.store_string(data if data is String else JSON.stringify(data))
		file.close()

func _read_fixture(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _run() -> void:
	var store: RefCounted = _fresh("normal")
	_check(store.entries.size() == 3, "三关目录")
	if store.entries.size() == 3:
		_check(store.entries[0].id == "c01_01" and store.entries[1].id == "c01_02" and store.entries[2].id == "c01_03", "使用新三关ID")
	if store.entries.size() != 3:
		return
	_check(store.is_unlocked(0) and not store.is_unlocked(1) and not store.is_unlocked(2), "初始解锁")
	_check(not store.is_unlocked(-1) and not store.is_unlocked(3), "拒绝非法索引")
	_check(store.first_unfinished() == 0 and not store.has_resume(), "新档无恢复槽")
	var session: RefCounted = _session(store, 0)
	_check(store.save_session(0, session).ok and store.has_resume(), "空操作也可保存恢复")
	var initial: String = Rules.fingerprint(session.state)
	_perform(session, "U")
	session.used_hint = true
	_check(store.save_session(0, session).ok, "保存未完成局面")
	var restarted := _fixture_store(_root.path_join("normal"))
	_check(restarted.load_all().ok and restarted.has_resume(), "新实例加载恢复")
	var restored: Dictionary = restarted.restore_session()
	_check(restored.ok, "重放有效")
	if restored.ok:
		_check(restored.session.state.actors[restored.session.state.active_actor_id] == Vector3i(2, 5, 0), "新首关U后的三维位置")
		var state_hash: String = Rules.fingerprint(restored.session.state)
		for field: String in ["active_map_id", "active_actor_id", "status", "failed", "cell_overrides"]:
			var mutated: Dictionary = restored.session.state.duplicate(true)
			if field == "failed":
				mutated[field] = true
			elif field == "cell_overrides":
				mutated[field] = {restored.session.state.active_map_id: {Vector3i(2, 5, 0): "wall"}}
			else:
				mutated[field] = "different"
			_check(Rules.fingerprint(mutated) != state_hash, "全态hash包含：" + field)
		_check(restored.session.state.level_hash == store.content_hash(session.definition), "新状态hash与Store一致")
		_check(restored.session.used_hint, "恢复提示标记")
		_check(Rules.fingerprint(restored.session.state) == Rules.fingerprint(session.state), "恢复完整状态")
		_check(restored.session.undo() and Rules.fingerprint(restored.session.state) == initial, "重建历史后撤销")
	_finish(store, session, 0)
	var completion: Dictionary = store.record_complete(0, session)
	_check(completion.ok, "完成记录落盘：" + completion.error)
	_check(store.is_completed(0) and store.is_unlocked(1) and not store.is_unlocked(2), "下一关解锁")
	_check(not store.has_resume() and not store.best_label(0).is_empty(), "完成清槽且成绩可见")
	_check(session.undo() and not session.state.completed and session.state.status == "playing", "完成后撤销恢复playing")
	_check(store.save_session(0, session).ok and store.restore_session().ok, "完成撤销后可恢复")
	_check(store.is_completed(0) and store.clear_resume().ok, "撤销不撤销已获成绩")
	_check(store.profile.completed[0].latest_run.used_hint and store.profile.completed[0].latest_run.has("completed_at"), "成绩提示及日期")
	for index: int in [1, 2]:
		var next: RefCounted = _session(store, index)
		_finish(store, next, index)
		_check(next.state.completed and store.record_complete(index, next).ok, "完成其余关")
	_check(store.first_unfinished() == -1, "全完成返回-1")
	var completed_restart := _fixture_store(_root.path_join("normal"))
	_check(completed_restart.load_all().ok and completed_restart.first_unfinished() == -1 and completed_restart.is_completed(2), "完成进度重启持久化")
	_check(not completed_restart.has_resume(), "重启后完成槽不复活")
	_check(completed_restart.last_warning.is_empty(), "正常完成的空槽不误报恢复损坏")
	_check(not store.record_complete(1, session).ok, "拒绝关卡身份不符的成绩")
	var changed: Dictionary = store.entries[0].definition.duplicate(true)
	var original_hash: String = store.content_hash(changed)
	changed.title = "改名"
	changed.revision += 1
	changed.metadata = {"note": "ignored"}
	_check(store.content_hash(changed) == original_hash, "展示元数据不影响内容hash")
	changed.actors[0].position = [1, 1, 0]
	changed.active_actor_id = "different"
	_check(store.content_hash(changed) != original_hash, "规则字段改变hash")
	_check(store.save_settings({"free_select": true, "reduce_motion": true, "window_mode": "fullscreen", "master_volume": 0.25}).ok, "设置保存")
	var settings_restart := _fixture_store(_root.path_join("normal"))
	_check(settings_restart.load_all().ok and settings_restart.settings.master_volume == 0.25 and settings_restart.settings.reduce_motion, "设置持久化")
	_check(not store.save_settings({"master_volume": 2}).ok and not store.save_settings({"unknown": true}).ok, "设置拒绝无效值")
	_check(not store.is_unlocked(100), "自由选关仍拒绝非法索引")
	_backup_and_future()
	_tampered_resume()
	_write_failure()
	_pending_retry()
	_legacy_resume()
	_old_profile()

func _pending_retry() -> void:
	var store: RefCounted = _fresh("pending_retry")
	var session: RefCounted = _session(store, 0)
	_finish(store, session, 0)
	var directory: String = _root.path_join("pending_retry")
	var blocked_profile: String = directory.path_join("profile.json.tmp")
	_check(DirAccess.make_dir_absolute(blocked_profile) == OK, "建立进度写入故障")
	_check(not store.record_complete(0, session).ok and store.has_pending(), "失败通关留待保存")
	_check(session.undo(), "保存失败后可撤销通关")
	_check(not store.save_session(0, session).ok and store.has_pending(), "恢复槽写成功不能掩盖进度失败")
	_check(DirAccess.remove_absolute(blocked_profile) == OK, "解除测试进度故障")
	_check(store.save_session(0, session).ok and not store.has_pending(), "故障解除后局面保存同时重试成绩")
	var reloaded := _fixture_store(directory)
	_check(reloaded.load_all().ok and reloaded.is_completed(0) and reloaded.has_resume(), "重启保留已获成绩与撤销后活动局面")
	var blocked_settings: String = directory.path_join("settings.json.tmp")
	_check(DirAccess.make_dir_absolute(blocked_settings) == OK, "建立设置写入故障")
	_check(not store.save_settings({"free_select": true}).ok and store.has_pending(), "设置失败保留待保存值")
	_check(DirAccess.remove_absolute(blocked_settings) == OK, "解除测试设置故障")
	_check(store.flush_pending().ok and not store.has_pending(), "不修改设置也可重试")
	var preferences := _fixture_store(directory)
	_check(preferences.load_all().ok and preferences.settings.free_select, "原设置值重试成功持久化")

func _backup_and_future() -> void:
	var store: RefCounted = _fresh("backup")
	_check(store.save_settings({"master_volume": 0.4}).ok, "首次设置保存")
	_check(store.save_settings({"master_volume": 0.6}).ok, "再次保存建立备份")
	var path: String = _root.path_join("backup/settings.json")
	_put(path, "{broken")
	var recovered := _fixture_store(_root.path_join("backup"))
	_check(recovered.load_all().ok and recovered.settings.master_volume == 0.4 and not recovered.last_warning.is_empty(), "坏主读有效bak且游戏可开始")
	_check(recovered.save_settings({"reduce_motion": true}).ok, "恢复后可保存")
	_check(_read_fixture(path + ".bak").master_volume == 0.4, "坏主不污染备份")
	_put(path, {"schema_version": 99, "future_data": "preserve"})
	var before: String = FileAccess.get_file_as_string(path)
	var future := _fixture_store(_root.path_join("backup"))
	_check(future.load_all().ok and not future.last_warning.is_empty(), "未来设置警告不阻断游戏")
	_check(not future.save_settings({"free_select": true}).ok, "拒绝覆盖未来版本")
	_check(FileAccess.get_file_as_string(path) == before and future.settings.free_select, "保留文件及待保存内存")
	var broken: RefCounted = _fresh("broken")
	_put(_root.path_join("broken/profile.json"), "bad")
	_put(_root.path_join("broken/resume.json"), {"schema_version": 99})
	_check(broken.load_all().ok and not broken.has_resume() and not broken.last_warning.is_empty(), "坏本地数据不阻断目录")

func _tampered_resume() -> void:
	var store: RefCounted = _fresh("tampered")
	var session: RefCounted = _session(store, 0)
	_perform(session, "U")
	_check(store.save_session(0, session).ok, "生成有效恢复样本")
	var path: String = _root.path_join("tampered/resume.json")
	var valid: Dictionary = _read_fixture(path)
	var variants: Array[Dictionary] = []
	var bad: Dictionary = valid.duplicate(true)
	bad.level_hash = "0".repeat(64)
	variants.append(bad)
	bad = valid.duplicate(true)
	bad.commands = [{"type": "teleport", "direction": "U"}]
	variants.append(bad)
	bad = valid.duplicate(true)
	bad.commands = [{"type": "move", "direction": "U", "extra": true}]
	variants.append(bad)
	bad = valid.duplicate(true)
	bad.used_hint = "true"
	variants.append(bad)
	bad = valid.duplicate(true)
	bad.extra = true
	variants.append(bad)
	bad = valid.duplicate(true)
	bad.move_count = 999
	variants.append(bad)
	bad = valid.duplicate(true)
	bad.final_state_hash = "f".repeat(64)
	variants.append(bad)
	bad = valid.duplicate(true)
	bad.commands = []
	bad.commands.resize(10001)
	variants.append(bad)
	for variant: Dictionary in variants:
		_put(path, variant)
		var reader := _fixture_store(_root.path_join("tampered"))
		_check(reader.load_all().ok and not reader.has_resume() and not reader.restore_session().ok, "拒绝篡改恢复且仍能开始")
	# 完成命令后不能继续，完成局面也不能当作未完成恢复槽。
	_finish(store, session, 0)
	var complete: Dictionary = valid.duplicate(true)
	complete.commands = session.commands.duplicate(true)
	complete.final_state_hash = Rules.fingerprint(session.state)
	for key: String in Store.COUNTERS:
		complete[key] = session.state[key]
	_put(path, complete)
	var reader := _fixture_store(_root.path_join("tampered"))
	_check(reader.load_all().ok and not reader.has_resume(), "拒绝已完成恢复槽")
	complete.commands.append({"type": "move", "direction": "D"})
	_put(path, complete)
	_check(reader.load_all().ok and not reader.has_resume(), "拒绝提前完成后继续命令")

func _write_failure() -> void:
	var store: RefCounted = _fresh("write_fail")
	var path: String = _root.path_join("write_fail/settings.json.tmp")
	_check(DirAccess.make_dir_absolute(path) == OK, "建立临时文件路径冲突")
	_check(not store.save_settings({"reduce_motion": true}).ok and store.settings.reduce_motion, "写失败保留内存")
	_check(DirAccess.remove_absolute(path) == OK, "移除本测试空目录冲突")
	_check(store.save_settings({}).ok, "故障解除后重试成功")
	var reader := _fixture_store(_root.path_join("write_fail"))
	_check(reader.load_all().ok and reader.settings.reduce_motion, "重试结果可恢复")

func _legacy_resume() -> void:
	var store: RefCounted = _fresh("legacy")
	var path: String = _root.path_join("legacy/resume.json")
	var legacy: Dictionary = {"schema_version": 2, "rules_version": 1, "commands": [], "legacy_payload": "必须保留"}
	_put(path, legacy)
	var before: String = FileAccess.get_file_as_string(path)
	_check(store.load_all().ok and not store.has_resume() and "旧规则不可恢复" in store.last_warning, "旧resume2明确不可恢复")
	_check(FileAccess.get_file_as_string(path) == before, "读取不更改旧槽")
	var blocked: String = _root.path_join("legacy/resume-v2.json")
	_check(DirAccess.make_dir_absolute(blocked) == OK, "模拟旧槽备份失败")
	_check(not store.save_session(0, _session(store, 0)).ok and store.has_pending(), "备份失败阻止新槽覆盖并保留脏快照")
	_check(FileAccess.get_file_as_string(path) == before, "备份失败原槽完整")
	_check(DirAccess.remove_absolute(blocked) == OK and store.flush_pending().ok, "备份恢复后重试")
	_check(FileAccess.get_file_as_string(blocked) == before and _read_fixture(path).schema_version == 3, "旧槽字节保留且新槽schema3")
	_put(path + ".bak", {"schema_version": 99, "future": "保留"})
	var future_bytes: String = FileAccess.get_file_as_string(path + ".bak")
	_check(not store.clear_resume().ok and FileAccess.get_file_as_string(path + ".bak") == future_bytes, "未来恢复备份不可覆盖")
	_put(path, {"schema_version": 99, "future": "主槽"})
	var future_main: String = FileAccess.get_file_as_string(path)
	_check(not store.save_session(0, _session(store, 0)).ok and FileAccess.get_file_as_string(path) == future_main, "未来恢复主槽不可当旧版覆盖")

func _old_profile() -> void:
	var store: RefCounted = _fresh("old_profile")
	var session: RefCounted = _session(store, 0)
	_finish(store, session, 0)
	_check(store.record_complete(0, session).ok, "建立成绩样本")
	var path: String = _root.path_join("old_profile/profile.json")
	var old: Dictionary = _read_fixture(path)
	old.completed[0].level_id = "c1_01"
	_put(path, old)
	var reader := _fixture_store(_root.path_join("old_profile"))
	_check(reader.load_all().ok and reader.profile.completed.size() == 1, "旧profile2成绩保留")
	_check(not reader.is_completed(0) and not reader.is_unlocked(1), "旧c1成绩不解锁新c01")
	old.completed[0].level_id = "c01_01"
	old.completed[0].level_hash = "0".repeat(64)
	_put(path, old)
	reader = _fixture_store(_root.path_join("old_profile"))
	_check(reader.load_all().ok and not reader.is_completed(0) and not reader.is_unlocked(1), "同ID不同hash成绩不计当前完成或解锁")
	_put(path, {"schema_version": 99, "future": true})
	var before: String = FileAccess.get_file_as_string(path)
	_check(not reader.record_complete(0, session).ok and FileAccess.get_file_as_string(path) == before, "未来profile不可覆盖")

func _fixture_store(directory: String) -> RefCounted:
	return Store.new(directory, "res://tests/fixtures/catalog_chapter01.json")
