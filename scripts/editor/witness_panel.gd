extends VBoxContainer
## 解法证明与草稿分离；只有公共规则重放通过的证明才随文件保存。
signal replay_requested(definition: Dictionary, commands: Array)
const Witness = preload("res://scripts/editor/solution_witness.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var definition_provider: Callable
var _proof: Dictionary = {}
var _status: Label
var _verifier: RefCounted
var _generation: int = 0
var _busy: bool = false

func _ready() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	_button(row, "验证随附解法", _verify_embedded)
	_button(row, "回放已验证解法", _replay)
	_button(row, "清除验证结果", func() -> void:
		cancel()
		_proof = {}
		refresh())
	_button(row, "取消验证", cancel)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	refresh()

func _button(parent: Node, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)

func refresh() -> void:
	if not is_instance_valid(_status) or not definition_provider.is_valid(): return
	var data: Dictionary = definition_provider.call()
	if not _proof.is_empty() and _proof.level_hash != Codec.content_hash(data):
		_proof = {}
		cancel()
	if _busy: return
	_status.text = "已验证解法：%d动作；保存或导出时附带，可回放。" % _proof.commands.size() if not _proof.is_empty() else ("文件附有未验证解法，请先验证；也可自行试玩或检查可解性。" if data.has("witness") else "尚无已验证解法；试玩通关或求解成功后自动记录。")

func attach(data: Dictionary) -> Dictionary:
	var output: Dictionary = data.duplicate(true)
	output.erase("witness")
	if not _proof.is_empty() and _proof.level_hash == Codec.content_hash(data): output.witness = _proof.duplicate(true)
	return output

func capture(data: Dictionary, commands: Array) -> void:
	await _run(data.duplicate(true), commands.duplicate(true), null)

func _verify_embedded() -> void:
	var data: Dictionary = definition_provider.call()
	if not data.has("witness"):
		_status.text = "当前关卡没有随附解法。"
		return
	await _run(data, [], data.witness)

func _run(data: Dictionary, commands: Array, embedded: Variant) -> void:
	cancel()
	_generation += 1
	var generation: int = _generation
	var verifier := Witness.new()
	_verifier = verifier
	_busy = true
	_status.text = "正在验证解法，可取消；编辑后旧结果不会应用。"
	var result: Dictionary
	if embedded == null: result = await verifier.create(data, commands)
	else: result = await verifier.verify(data, embedded)
	if generation != _generation: return
	_busy = false
	var current: Dictionary = definition_provider.call()
	if Codec.content_hash(data) != Codec.content_hash(current):
		_proof = {}
		_status.text = "布局已改变，旧解法不再适用。"
		return
	if result.status == "verified":
		_proof = result.witness.duplicate(true)
		refresh()
	else:
		_proof = {}
		_status.text = "解法%s：%s" % ["未验证" if result.status == "unknown" else "无效", result.reason]

func cancel() -> void:
	_generation += 1
	if is_instance_valid(_verifier): _verifier.cancel()
	_busy = false
	if is_instance_valid(_status): _status.text = "验证已取消，可重新检查。"

func _replay() -> void:
	var data: Dictionary = definition_provider.call()
	if _proof.is_empty() or _proof.level_hash != Codec.content_hash(data):
		_status.text = "请先得到当前布局的有效解法。"
		return
	replay_requested.emit(data.duplicate(true), _proof.commands.duplicate(true))

func _exit_tree() -> void:
	cancel()
