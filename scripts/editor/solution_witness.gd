extends RefCounted
## 离线见证只证明公共规则重放完成，不证明最优性；不读写玩家资源。
const Loader = preload("res://scripts/core/level_loader.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const MAX_COMMANDS: int = 10000
const KEYS: Array[String] = ["schema_version", "rules_version", "level_hash", "commands", "final_state_hash"]
var cancelled: bool = false

func cancel() -> void:
	cancelled = true

func create(definition: Dictionary, commands: Array, budget_ms: int = 2000) -> Dictionary:
	var start: int = Time.get_ticks_msec()
	# 在首次让帧前取得快照，调用者之后的修改不影响本次作业。
	var data: Dictionary = definition.duplicate(true)
	var sequence: Array = commands.duplicate(true)
	await (Engine.get_main_loop() as SceneTree).process_frame
	var stop: String = _stop(start, budget_ms)
	if not stop.is_empty(): return _result("unknown", stop)
	if sequence.is_empty() or sequence.size() > MAX_COMMANDS:
		return _result("invalid", "命令数必须为1..10000。")
	for index: int in range(sequence.size()):
		if not _command_valid(sequence[index]): return _result("invalid", "非法命令：" + str(index))
		if (index + 1) % 32 == 0:
			await (Engine.get_main_loop() as SceneTree).process_frame
			stop = _stop(start, budget_ms)
			if not stop.is_empty(): return _result("unknown", stop)
	var checked: Dictionary = Loader.validate(data)
	stop = _stop(start, budget_ms)
	if not stop.is_empty(): return _result("unknown", stop)
	if not checked.ok: return _result("invalid", "关卡结构无效。")
	var session := Session.new()
	session.configure(checked.definition)
	for index: int in range(sequence.size()):
		stop = _stop(start, budget_ms)
		if not stop.is_empty(): return _result("unknown", stop)
		if session.state.completed: return _result("invalid", "完成后仍有多余命令。")
		var step: Dictionary = session.perform(sequence[index])
		stop = _stop(start, budget_ms)
		if not stop.is_empty(): return _result("unknown", stop)
		if not step.accepted or session.state.get("failed", false):
			return _result("invalid", "重放失败：" + str(index) + " " + str(step.reason))
		if (index + 1) % 32 == 0:
			await (Engine.get_main_loop() as SceneTree).process_frame
	if not session.state.completed: return _result("invalid", "最终局面未完成。")
	var witness: Dictionary = {"schema_version": 1, "rules_version": 2, "level_hash": Codec.content_hash(checked.definition), "commands": sequence, "final_state_hash": Rules.fingerprint(session.state)}
	stop = _stop(start, budget_ms)
	if not stop.is_empty(): return _result("unknown", stop)
	return _result("verified", "", witness)

func verify(definition: Dictionary, witness: Variant, budget_ms: int = 2000) -> Dictionary:
	var start: int = Time.get_ticks_msec()
	var data: Dictionary = definition.duplicate(true)
	var proof: Variant = witness.duplicate(true) if witness is Dictionary else null
	await (Engine.get_main_loop() as SceneTree).process_frame
	var stop: String = _stop(start, budget_ms)
	if not stop.is_empty(): return _result("unknown", stop)
	if not proof is Dictionary or not _exact_keys(proof, KEYS):
		return _result("invalid", "见证字段不匹配。")
	# JSON解析将数字读成float；仅接受相应的整数值，不接受布尔或字符串。
	if not _version(proof.schema_version, 1) or not _version(proof.rules_version, 2):
		return _result("invalid", "见证版本不受支持。")
	if not _hash_valid(proof.level_hash) or not _hash_valid(proof.final_state_hash) or not proof.commands is Array:
		return _result("invalid", "见证字段类型或哈希格式无效。")
	var checked: Dictionary = Loader.validate(data)
	stop = _stop(start, budget_ms)
	if not stop.is_empty(): return _result("unknown", stop)
	if not checked.ok: return _result("invalid", "关卡结构无效。")
	if proof.level_hash != Codec.content_hash(checked.definition):
		return _result("invalid", "关卡内容哈希不匹配。")
	var result: Dictionary = await create(checked.definition, proof.commands, budget_ms - (Time.get_ticks_msec() - start))
	if result.status != "verified": return result
	stop = _stop(start, budget_ms)
	if not stop.is_empty(): return _result("unknown", stop)
	if result.witness.final_state_hash != proof.final_state_hash:
		return _result("invalid", "最终状态哈希不匹配。")
	return result

func _stop(start: int, budget_ms: int) -> String:
	if cancelled: return "已取消，不能据此判无解。"
	if Time.get_ticks_msec() - start >= budget_ms: return "达到真实时间预算，不能据此判无解。"
	return ""

static func _command_valid(value: Variant) -> bool:
	if value is Dictionary and value.size() == 2 and value.get("type") is String and value.get("type") == "operate" and value.get("station_id") is String: return true
	if value is Dictionary and value == {"type": "power_push"}: return true
	return value is Dictionary and _exact_keys(value, ["type", "direction"]) and value.type is String and value.direction is String and value.type in ["move", "climb", "wall_bomb", "spring", "glue", "magnet"] and value.direction in ["U", "D", "L", "R"]

static func _exact_keys(value: Dictionary, keys: Array) -> bool:
	if value.size() != keys.size(): return false
	for key: Variant in value:
		if not key is String or not keys.has(key): return false
	return true

static func _version(value: Variant, expected: int) -> bool:
	return (value is int or value is float) and value == expected

static func _hash_valid(value: Variant) -> bool:
	if not value is String or value.length() != 64: return false
	for character: String in value:
		if not character in "0123456789abcdef": return false
	return true

static func _result(status: String, reason: String, witness: Dictionary = {}) -> Dictionary:
	return {"status": status, "reason": reason, "witness": witness}

