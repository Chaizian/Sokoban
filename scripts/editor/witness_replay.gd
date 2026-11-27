extends Control
## 独立只读回放会话；从不连接进度与成绩仓库。
signal closed
const Session = preload("res://scripts/game/game_session.gd")
const Board = preload("res://scripts/ui/board_view_3d.gd")
const Style = preload("res://scripts/ui/ui_style.gd")
var definition: Dictionary = {}
var commands: Array = []
var _session: RefCounted
var _board: Control
var _label: Label
var _timer: Timer
var _play: Button
var _index: int = 0

func _ready() -> void:
	theme = Style.create_theme()
	var background := ColorRect.new()
	background.color = Color("111d26")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 18)
	var column := VBoxContainer.new()
	margin.add_child(column)
	_label = Label.new()
	column.add_child(_label)
	_board = Board.new()
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_board)
	var row := HBoxContainer.new()
	column.add_child(row)
	_button(row, "上一步 ←", _previous)
	_button(row, "下一步 →", _next)
	_play = _button(row, "自动播放", func() -> void:
		if _timer.is_stopped(): _timer.start()
		else: _timer.stop()
		_refresh())
	_button(row, "从头回放", func() -> void:
		_timer.stop()
		_session.restart()
		_index = 0
		_refresh())
	_button(row, "返回编辑器 Esc", func() -> void: closed.emit())
	_timer = Timer.new()
	_timer.wait_time = 0.45
	_timer.timeout.connect(_next)
	add_child(_timer)
	_session = Session.new()
	_session.configure(definition)
	_refresh()

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _next() -> void:
	if _index >= commands.size():
		_timer.stop()
		_refresh()
		return
	var result: Dictionary = _session.perform(commands[_index])
	if not result.accepted:
		_timer.stop()
		_label.text = "解法无法继续，返回编辑器重新验证。"
		return
	_index += 1
	if _index == commands.size(): _timer.stop()
	_refresh()

func _previous() -> void:
	_timer.stop()
	if _session.undo(): _index -= 1
	_refresh()

func _refresh() -> void:
	_label.text = "解法回放 · %s   %d / %d   %s" % [definition.title, _index, commands.size(), "完成" if _session.state.completed else ""]
	_board.display(definition, _session.state)
	_play.text = "自动播放" if _timer.is_stopped() else "暂停回放"

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.physical_keycode:
		KEY_LEFT: _previous()
		KEY_RIGHT: _next()
		KEY_ESCAPE: closed.emit()
		_: return
	get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	if is_instance_valid(_timer): _timer.stop()
