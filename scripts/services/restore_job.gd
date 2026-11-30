class_name RestoreJob
extends RefCounted
## 主线程分帧重放；单个规则事务不可中断，时间预算仅为软上界。
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const COUNTERS: Array[String] = ["action_count", "move_count", "push_count", "pull_count", "item_use_count"]
var done: bool = false
var result: Dictionary = {}
var processed: int = 0
var total: int = 0
var identity: String
var owner_ref: WeakRef
var _data: Dictionary
var _session: RefCounted
var _index: int = -1
var _completed: bool

func _init(data: Dictionary, entries: Array[Dictionary], validator: Callable, completed: bool, owner: WeakRef, key: String, max_bytes: int) -> void:
	owner_ref = owner
	identity = key
	_completed = completed
	_data = data.duplicate(true)
	if JSON.stringify(_data).to_utf8_buffer().size() > max_bytes or not validator.call(_data) or _data.has("empty"):
		_fail("没有有效恢复槽")
		return
	total = _data.commands.size()
	for i: int in range(entries.size()):
		if entries[i].id == _data.level_id: _index = i
	if _index < 0 or Codec.content_hash(entries[_index].definition) != _data.level_hash:
		_fail("恢复关卡内容已改变")
		return
	_session = Session.new()
	_session.configure(entries[_index].definition)

func step(max_commands: int = 64, budget_usec: int = 2000) -> void:
	if done: return
	var start: int = Time.get_ticks_usec()
	var count: int = 0
	while processed < total:
		var command: Variant = _data.commands[processed]
		if _session.state.completed or not command is Dictionary or not _session.perform(command).accepted:
			_fail("恢复命令无效或提前完成")
			return
		processed += 1
		count += 1
		if count >= maxi(1, max_commands) or (budget_usec > 0 and Time.get_ticks_usec() - start >= budget_usec): break
	if processed == total:
		_finalize()

func _finalize() -> void:
	if _session.state.completed != _completed or Rules.fingerprint(_session.state) != _data.final_state_hash:
		_fail("恢复状态校验失败")
		return
	for key: String in COUNTERS:
		if _session.state[key] != _data[key]:
			_fail("恢复计数不一致")
			return
	_session.used_hint = _data.used_hint
	result = {"ok": true, "error": "", "index": _index, "session": _session}
	_session = null
	done = true
	_data = {}

func cancel() -> void:
	# 即便末步刚完成、尚未移交，也允许控制器的取消意图丢弃结果。
	_fail("恢复已取消")

func _fail(message: String) -> void:
	result = {"ok": false, "error": message, "level_id": str(_data.get("level_id", "")), "command_index": processed}
	done = true
	_session = null
	_data = {}
