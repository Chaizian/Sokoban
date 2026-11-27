extends Control
## 游玩页面：规则交给GameSession，路由/持久化交给AppRoot。

signal session_updated(session: RefCounted)
signal navigation_requested(target: String)

const LevelLoader = preload("res://scripts/core/level_loader.gd")
const GameSession = preload("res://scripts/game/game_session.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")
const BoardView = preload("res://scripts/ui/board_view_3d.gd")
const Feedback = preload("res://scripts/ui/action_feedback.gd")
const Controls = preload("res://scripts/ui/context_controls.gd")
const GoalRules = preload("res://scripts/core/goal_rules.gd")
const LEVEL_PATH: String = "res://data/levels/c01_01.json"
const TEXT: Dictionary = {
	"brand": "库洛推箱子  /  仓库作业",
	"intro": "第一章 · 仓库作业",
	"help": "把每只货箱推到目标框。\n\n方向键 / WASD：按画面方向移动\n站到箱后即可推动，每次一箱。\n本关不能拉箱，别推入死角。\n\nZ：撤销一步\nX：回退关键动作\nR：确认重开\nEsc：暂停 / 恢复\n[ / ]：旋转视角\nV：俯视，C：复位",
	"legend": "戴帽小人：搬运员\n木框箱：待归位货箱\n薄荷色边框：目标\n箱顶亮色标记：已归位\n浅色石块：固定墙",
	"footer": "离线单机 · 每次按下一步 · Z撤销 / X回退关键动作",
}

var level_definition: Dictionary = {}
var initial_session: GameSession
var campaign_mode: bool = false
var final_level: bool = false
var demo_mode: bool = false
var editor_mode: bool = false
var chapter_title: String = "第一章 · 仓库作业"
var demo_title: String = "机制验证 · 技术演示"
var _controls_hint: Label
var _match_hint: Label
var _pending_bomb: Dictionary = {}
var level_number: int = 1
var _session: GameSession
var _board: BoardView
var _title: Label
var _stats: Label
var _status: Label
var _undo_button: Button
var _rewind_button: Button
var _restart_button: Button
var _pause_button: Button
var _overlay: ColorRect
var _modal_title: Label
var _modal_body: Label
var _primary_button: Button
var _secondary_button: Button
var _modal: String = ""
var _return_modal: String = ""
var _loaded: bool = false
var _navigation_row: HBoxContainer
var _replay_button: Button
var _retry_button: Button
var _hint_index: int = 0
var _camera_guide: Label
var _lesson: Label
var _walls_button: Button
var _help_details: VBoxContainer
var _help_toggle: Button
var _facing: String = "U"
var _sound: AudioStreamPlayer
var _context_hint: Label

func _ready() -> void:
	_sound = Feedback.new()
	add_child(_sound)
	_build_ui()
	get_window().focus_exited.connect(_on_focus_exited)
	_load_level()

func _build_ui() -> void:
	theme = UiStyle.create_theme()
	var background: ColorRect = ColorRect.new()
	background.color = Color("111d26")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin: MarginContainer = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	column.add_child(header)
	_label(header, "关卡编辑器 · 试玩" if editor_mode else (demo_title if demo_mode else chapter_title), 18, Color("efba62"))
	var header_space := Control.new()
	header_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_space)
	_stats = _label(header, "总动作 0   /   移动 0   /   推动 0", 18)
	_title = _label(column, TEXT.intro, 28)
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	column.add_child(body)
	_board = BoardView.new()
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_board)
	var help_scroll: ScrollContainer = ScrollContainer.new()
	help_scroll.custom_minimum_size.x = 292
	help_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(help_scroll)
	var help: VBoxContainer = VBoxContainer.new()
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help.add_theme_constant_override("separation", 12)
	var help_panel := PanelContainer.new()
	help_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_scroll.add_child(help_panel)
	help_panel.add_child(help)
	_label(help, "本关思路", 20, Color("efba62"))
	_lesson = _label(help, "", 18, Color("79dbc5"))
	_lesson.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lesson.custom_minimum_size.x = 250
	_controls_hint = _label(help, "方向键 / WASD 移动\nZ 撤销 · X 回退 · H 提示", 17)
	_match_hint = _label(help, "", 18, Color("79dbc5"))
	_match_hint.hide()
	_context_hint = _label(help, "", 18, Color("efba62"))
	_context_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(help, "观察地图", 18, Color("efba62"))
	var camera_buttons := HBoxContainer.new()
	help.add_child(camera_buttons)
	_button(camera_buttons, "左转 [", func() -> void: _change_camera(-1))
	_button(camera_buttons, "右转 ]", func() -> void: _change_camera(1))
	var camera_modes := HBoxContainer.new()
	help.add_child(camera_modes)
	_button(camera_modes, "俯视 V", _toggle_top_view)
	_button(camera_modes, "复位 C", _reset_camera)
	_walls_button = _button(help, "完整墙 B", _toggle_walls)
	_camera_guide = _label(help, "", 16, Color("95a9b6"))
	_camera_guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_camera_guide.custom_minimum_size.x = 275
	_board.camera_changed.connect(_update_camera_guide)
	_help_toggle = _button(help, "操作与图例 ＋", _toggle_help)
	_help_details = VBoxContainer.new()
	_help_details.add_theme_constant_override("separation", 12)
	help.add_child(_help_details)
	_label(_help_details, TEXT.help, 17)
	_label(_help_details, TEXT.legend, 17)
	_help_details.hide()
	_status = _label(column, "准备就绪：观察目标，再开始搬运。")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var toolbar: HBoxContainer = HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 10)
	column.add_child(toolbar)
	_undo_button = _button(toolbar, "撤销 Z", _undo)
	_rewind_button = _button(toolbar, "回退关键动作 X", _rewind)
	_restart_button = _button(toolbar, "重开 R", _request_restart)
	_pause_button = _button(toolbar, "暂停 Esc", _toggle_pause)
	_button(toolbar, "提示 H", _show_hint)
	_retry_button = _button(toolbar, "重试保存", func() -> void: navigation_requested.emit("retry_save"))
	_retry_button.hide()
	_overlay = ColorRect.new()
	_overlay.color = Color(0.03, 0.07, 0.10, 0.72)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dialog: VBoxContainer = VBoxContainer.new()
	dialog.custom_minimum_size.x = 540
	dialog.add_theme_constant_override("separation", 22)
	var modal_card := PanelContainer.new()
	modal_card.add_theme_stylebox_override("panel", UiStyle.panel(Color("1b3040"), 26))
	center.add_child(modal_card)
	modal_card.add_child(dialog)
	_modal_title = _label(dialog, "", 30, Color("efba62"))
	_modal_body = _label(dialog, "")
	_modal_body.custom_minimum_size.x = 540
	_modal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	dialog.add_child(buttons)
	_primary_button = _button(buttons, "", _modal_primary)
	_primary_button.theme_type_variation = "PrimaryButton"
	_secondary_button = _button(buttons, "", _modal_secondary)
	_navigation_row = HBoxContainer.new()
	dialog.add_child(_navigation_row)
	_replay_button = _button(_navigation_row, "重玩本关", _request_restart)
	var select_button: Button = _button(_navigation_row, "返回选关", func() -> void: navigation_requested.emit("select"))
	select_button.visible = not editor_mode
	_button(_navigation_row, "返回编辑器" if editor_mode else "返回主菜单", func() -> void: navigation_requested.emit("menu"))
	_overlay.hide()

func _label(parent: Node, text: String, font_size: int = 18, color: Color = Color("dce5eb")) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	# 方向键永远属于棋盘；覆盖层由 Esc/Enter 及鼠标操作。
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _load_level() -> void:
	var result: Dictionary = LevelLoader.validate(level_definition) if not level_definition.is_empty() else LevelLoader.load_file(LEVEL_PATH)
	_loaded = bool(result.get("ok", false))
	if not _loaded:
		var errors: PackedStringArray = PackedStringArray(result.get("errors", []))
		_show_modal("error", "关卡加载失败", str(level_definition.get("id", "c01_01")) + "\n" + "\n".join(errors), "重试加载", "")
		_status.text = "无法加载关卡，请检查上方错误。"
		_set_toolbar_disabled(true)
		return
	_session = initial_session
	if _session == null:
		_session = GameSession.new()
		_session.configure(result.definition)
	_lesson.text = str(_session.definition.get("metadata", {}).get("lesson", _session.definition.get("metadata", {}).get("description", "")))
	_controls_hint.text = "方向键 / WASD 移动\nZ 撤销 · X 回退 · H 提示"
	if _session.definition.required_features.has("tagged_goals"):
		_controls_hint.text += "\n箱顶与目标图形相同才能归位\n错配可继续推，不会锁住箱子"
	if _session.definition.required_features.has("weighted_boxes"):
		var strength: int = int(_session.definition.actors[0].base_strength)
		_controls_hint.text += "\n当前搬运力量 %d · 普通箱重1 / 重箱重2\n力量不足时借用机关；胶组需整体运输" % strength
	if _session.definition.required_features.has("voxel_height"):
		_controls_hint.text += "\n台地自动攀上 · E 交互"
	if int(_session.definition.initial_inventory.get(_session.definition.active_actor_id, {}).get("wall_bomb", 0)) > 0:
		_controls_hint.text += "\n消耗道具前自动预览"
	if _session.definition.required_features.has("magnetic_tools"):
		_controls_hint.text += "\n磁体旁E预览：吸近/斥远一格\n只移动3格射线内最近的金属箱"
	if _session.definition.required_features.has("ice_elements"):
		_controls_hint.text += "\n❄冰箱冻结相邻水格，进入冻面会滑行\n火冰同格作用相消，先移开一方"
	if _session.definition.required_features.has("fire_elements"):
		_controls_hint.text += "\n♨火箱面接触融化冰障\n失去支撑的货物随后下落，可撤销"
	if _session.definition.required_features.has("water_elements"):
		_controls_hint.text += "\n≈水箱接触岩浆冷却成石台\n水箱不消耗 · 普通箱勿碰岩浆"
	if _session.definition.required_features.has("impact_breaking"):
		_controls_hint.text += "\n弹射/下落可撞碎标记支撑\n普通走路或推箱不会撞碎"
	if _session.definition.required_features.has("glue_boxes"):
		_controls_hint.text += "\n胶台旁E预览连接/解胶\n绿色连带是组合，按总重量运输"
	if _session.definition.required_features.has("portal_tiles"):
		_controls_hint.text += "\n同编号双环相连 · 出口占用则拒绝\n进入后传送一次，原动作可撤销"
	if _session.definition.required_features.has("ice_floors"):
		_controls_hint.text += "\n蓝色晶纹为冰面：沿原方向滑行\n障碍前或普通地面刹停"
	if _session.definition.required_features.has("spring_walls"):
		_controls_hint.text += "\n弹簧箭头为运输方向\nE预览落点，再E执行"
	if _session.definition.required_features.has("hazard_jets"):
		_controls_hint.text += "\n危险动作自动预览"
	_title.text = "%02d  /  %s" % [level_number, str(_session.definition.get("title", "第一份货"))]
	_close_modal()
	_refresh()

func _refresh() -> void:
	_board.display(_session.definition, _session.state)
	_refresh_context()
	_update_camera_guide()
	var state: Dictionary = _session.state
	_match_hint.visible = _session.definition.required_features.has("tagged_goals")
	if _match_hint.visible:
		_match_hint.text = "已配对 %d / %d" % [GoalRules.matched_count(_session.definition, state), _session.definition.goals.size()]
	_stats.text = "总动作 %d   /   移动 %d   /   推动 %d" % [state.action_count, state.move_count, state.push_count]
	var timers: Array[int] = []
	for group: Dictionary in state.get("glue_groups", {}).values():
		if group.has("turns_left"): timers.append(int(group.turns_left))
	if not timers.is_empty():
		timers.sort()
		_stats.text += "   /   胶余%d回合" % timers[0]
		if timers.size() > 1: _stats.text += "（%d组）" % timers.size()
	if _session.definition.required_features.has("voxel_collapse"):
		_stats.text += "   /   炸墙 %d" % int(state.get("inventory", {}).get(state.active_actor_id, {}).get("wall_bomb", 0))
	_set_toolbar_disabled(false)
	_undo_button.disabled = int(state.action_count) == 0 or _modal != ""
	_rewind_button.disabled = not _session.history.any(func(entry: Dictionary) -> bool: return entry.key_action) or _modal != ""
	if bool(state.completed):
		var primary: String = ("完成本章" if final_level else "下一关") if campaign_mode else "撤销最后一步 Z"
		if demo_mode:
			primary = "返回编辑器" if editor_mode else "返回主菜单"
		_show_modal("completed", "货物归位，作业完成", _stats.text + "\n可以继续挑战、撤销最后一步或重玩本关。", primary, "撤销最后一步 Z" if campaign_mode else "重玩本关")
	elif state.get("failed", false):
		_show_modal("failed", "搬运失败", "行动后触险、落物砸人、坠出地图或落点不可站立。\n撤销可还原刚才整个动作，也可以重开。", "撤销最后一步 Z", "重开本关")

func _set_toolbar_disabled(disabled: bool) -> void:
	for button: Button in [_undo_button, _rewind_button, _restart_button, _pause_button]:
		button.disabled = disabled

func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed:
		return
	if key.echo:
		get_viewport().set_input_as_handled()
		return
	var code: Key = key.physical_keycode
	if code == KEY_NONE:
		code = key.keycode
	# 覆盖层吞掉所有按键：关闭动作不会落到棋盘。
	if _modal != "":
		get_viewport().set_input_as_handled()
		if code == KEY_ESCAPE:
			if _modal in ["bomb", "action", "choose"]:
				_close_modal()
				_refresh()
			elif _modal == "pause":
				_toggle_pause()
			elif _modal == "restart":
				_modal_secondary()
			elif _modal == "hint":
				_close_modal()
				_refresh()
		elif code == KEY_ENTER or code == KEY_KP_ENTER or (code == KEY_E and _modal in ["bomb", "action", "choose"]):
			_modal_primary()
		elif _modal == "choose":
			var directions: Dictionary = {KEY_UP: "U", KEY_W: "U", KEY_DOWN: "D", KEY_S: "D", KEY_LEFT: "L", KEY_A: "L", KEY_RIGHT: "R", KEY_D: "R"}
			if directions.has(code): _select_interaction(_board.screen_direction(directions[code]))
		elif _modal in ["completed", "failed"] and code == KEY_Z:
			_undo()
		elif _modal == "completed" and code == KEY_X:
			_rewind()
		elif _modal in ["completed", "failed"] and code == KEY_R:
			_request_restart()
		return
	if not _loaded:
		return
	var direction: String = ""
	match code:
		KEY_UP, KEY_W: direction = "U"
		KEY_DOWN, KEY_S: direction = "D"
		KEY_LEFT, KEY_A: direction = "L"
		KEY_RIGHT, KEY_D: direction = "R"
		KEY_Z: _undo()
		KEY_X: _rewind()
		KEY_R: _request_restart()
		KEY_ESCAPE: _toggle_pause()
		KEY_H: _show_hint()
		KEY_E: _interact()
		KEY_BRACKETLEFT: _change_camera(-1)
		KEY_BRACKETRIGHT: _change_camera(1)
		KEY_V: _toggle_top_view()
		KEY_C: _reset_camera()
		KEY_B: _toggle_walls()
		_: return
	get_viewport().set_input_as_handled()
	if not direction.is_empty():
		_facing = _board.screen_direction(direction)
		_attempt(Controls.movement(_session.definition, _session.state, _facing))

func _attempt(command: Dictionary) -> void:
	var trial: Dictionary = GameSession.Rules.apply_command(_session.definition, _session.state, command)
	if trial.accepted and trial.state.failed:
		_preview_action(command)
		return
	var result: Dictionary = _session.perform(command)
	_sound.play_result(result)
	var messages: Dictionary = {"insufficient_strength": "箱子重量超过搬运力量，请借助机关或换运输路线。", "group_requires_transport": "胶组合需要整体运输，请解胶或使用足够承载的弹簧。", "history_full": "本局操作已达上限，请撤销或重开。", "group_too_heavy": "组合总重量超过搬运力量，先解胶或使用足够承载的弹簧。", "glued_box": "箱子粘在墙上，先到胶台旁按E解胶。", "blocked_portal_exit": "传送出口被占用，先清出落点；这次动作未执行。", "blocked_box": "箱后空间不足，不能推动；可用E选择爬箱。", "loaded_box": "箱上有物体，请先移开上方对象。", "unclimbable_wall": "墙不能登顶，请使用台地、箱子或落石。", "blocked_climb": "攀爬路径或落脚格被阻挡。"}
	_status.text = "动作已完成，随时可以撤销。" if result.accepted else str(messages.get(result.reason, "此方向无法通行；箱子可用E爬上，墙不能登顶。"))
	if result.accepted and result.get("events", []).any(func(e: Dictionary) -> bool: return e.get("type") == "element_conflict"):
		_status.text = "火冰同时作用，热冷相消：对应格保持原状。先移开一方。"
	_refresh()
	if result.accepted: session_updated.emit(_session)

func _refresh_context() -> void:
	_board.face_actor(_session.state.active_actor_id, _facing)
	if _session.state.completed or _session.state.failed:
		_context_hint.text = ""
		_board.show_context_target(null)
		return
	var candidates: Array[Dictionary] = Controls.interactions(_session.definition, _session.state)
	var selected: Dictionary = Controls.preferred(candidates, _facing)
	_context_hint.text = "E 选择交互目标" if candidates.size() > 1 else (("E " + selected.label) if not selected.is_empty() else "")
	if candidates.is_empty(): _context_hint.text = Controls.blocked_hint(_session.definition, _session.state)
	_board.show_context_target(selected.get("target"))

func _interact() -> void:
	var candidates: Array[Dictionary] = Controls.interactions(_session.definition, _session.state)
	var selected: Dictionary = Controls.preferred(candidates, _facing)
	if candidates.size() > 1 or selected.is_empty():
		if candidates.is_empty():
			var hint: String = Controls.blocked_hint(_session.definition, _session.state)
			_status.text = "附近没有可交互目标。" if hint.is_empty() else hint
			return
		_show_modal("choose", "选择交互目标", "按方向键选择相邻目标，再按E执行；Esc取消。", "交互 E", "取消 Esc")
		_pending_bomb = {}
		_board.show_context_target(null)
		return
	_execute_interaction(selected.command)

func _select_interaction(direction: String) -> void:
	for candidate: Dictionary in Controls.interactions(_session.definition, _session.state):
		if candidate.command.direction == direction:
			_pending_bomb = candidate.command.duplicate()
			_modal_body.text = "已选择：%s\n按E执行，方向键可换目标，Esc取消。" % candidate.label
			_board.show_context_target(candidate.target)
			return

func _execute_interaction(command: Dictionary) -> void:
	_facing = command.direction
	if command.type == "wall_bomb": _preview_bomb(command.direction)
	elif command.type in ["spring", "glue", "magnet"]: _preview_action(command)
	else: _attempt(command)

func _preview_action(command: Dictionary) -> void:
	var trial: Dictionary = GameSession.Rules.apply_command(_session.definition, _session.state, command)
	if not trial.accepted:
		_status.text = "该动作不可执行。"
		_refresh()
		return
	var broken_cells: Array[Vector3i] = []
	for event: Dictionary in trial.events:
		if event.type == "voxel_destroyed": broken_cells.append(event.position)
	_board.set_break_preview(broken_cells)
	_board.display(_session.definition, trial.state)
	_board.show_context_target(null)
	if command.type == "magnet":
		for event: Dictionary in trial.events:
			if event.get("type") == "box_moved": _board.show_context_target(event.to)
	_board.face_actor(_session.state.active_actor_id, _facing)
	_pending_bomb = command
	_show_modal("action", "粘胶变化预览" if command.type == "glue" else ("弹簧运输预览" if command.type == "spring" else ("磁力移动预览" if command.type == "magnet" else "危险动作预览")), "棋盘显示执行后的局面。\n红色十字为喷流危险格。\n%s\n按E确认，Esc取消。" % ("警告：执行后会失败！" if trial.state.failed else "执行后搬运员安全。"), "执行 E", "取消 Esc")

func _preview_bomb(direction: String) -> void:
	var command: Dictionary = {"type": "wall_bomb", "direction": direction}
	# 纯规则试算产生准确的破坏集合，不推进会话、历史或库存。
	var trial: Dictionary = GameSession.Rules.apply_command(_session.definition, _session.state, command)
	if not trial.accepted:
		_status.text = "没有可破坏的相邻支撑，或炸墙道具不足。"
		_refresh()
		return
	var cells: Array[Vector3i] = []
	var map_id: String = _session.state.active_map_id
	var old_cells: Dictionary = _session.state.cell_overrides[map_id]
	for cell: Vector3i in trial.state.cell_overrides[map_id]:
		if trial.state.cell_overrides[map_id][cell] == "air" and old_cells.get(cell, "") != "air":
			cells.append(cell)
	_board.set_break_preview(cells)
	_board.display(_session.definition, trial.state)
	_pending_bomb = command
	_show_modal("bomb", "确认破坏支撑？", "高亮的%d个支撑将消失，随后立即结算落下。\n消耗1枚炸墙道具；角色留在原位。\n%s\n按E确认，Esc取消。" % [cells.size(), "警告：预演结果会导致搬运失败，可在执行后撤销。" if trial.state.failed else "预演未发现坠落失败。"], "确认 E", "取消 Esc")

func _undo() -> void:
	if not _loaded:
		return
	_close_modal()
	var undone: bool = _session.undo()
	if undone: _sound.play_kind("undo")
	_status.text = "已撤销一步。" if undone else "没有可撤销的动作。"
	_refresh()
	session_updated.emit(_session)

func _rewind() -> void:
	if not _loaded:
		return
	_close_modal()
	_status.text = "已回到最近一次关键动作前。" if _session.rewind_key_action() else "没有可回退的关键动作。"
	_refresh()
	session_updated.emit(_session)

func _request_restart() -> void:
	if not _loaded:
		return
	_return_modal = _modal
	_show_modal("restart", "重新开始本关？", "本局位置、计数和撤销历史将重置。\nEnter 确认，Esc 取消。", "确认重开", "取消 Esc")

func _toggle_pause() -> void:
	if _modal == "pause":
		_close_modal()
		_refresh()
	elif _loaded and _modal == "":
		_show_modal("pause", "作业已暂停", "棋盘输入已锁定。\n点击继续或按 Esc 恢复；Enter 也可继续。", "继续作业", "重开本关")

func _on_focus_exited() -> void:
	if _loaded and _modal == "":
		_toggle_pause()

func _show_modal(kind: String, title: String, body: String, primary: String, secondary: String) -> void:
	_modal = kind
	# 破坏预览移到右侧，给棋盘上的真实破坏标记留出视野。
	var dialog: Control = _modal_body.get_parent() as Control
	var center: Control = dialog.get_parent().get_parent() as Control
	center.anchor_left = 0.68 if kind in ["bomb", "action", "choose"] else 0.0
	dialog.custom_minimum_size.x = 280 if kind in ["bomb", "action", "choose"] else 540
	_modal_body.custom_minimum_size.x = 280 if kind in ["bomb", "action", "choose"] else 540
	_modal_title.add_theme_font_size_override("font_size", 24 if kind in ["bomb", "action", "choose"] else 30)
	_overlay.color.a = 0.18 if kind in ["bomb", "action", "choose"] else 0.72
	_navigation_row.visible = campaign_mode and kind in ["pause", "completed", "failed"]
	_replay_button.visible = kind == "completed"
	_modal_title.text = title
	_modal_body.text = body
	_primary_button.text = primary
	_secondary_button.text = secondary
	_secondary_button.visible = not secondary.is_empty()
	_overlay.show()
	_set_toolbar_disabled(true)

func _close_modal() -> void:
	_modal = ""
	_overlay.hide()
	_pending_bomb = {}
	_board.set_break_preview([])
	if _loaded:
		_board.display(_session.definition, _session.state)

func _modal_primary() -> void:
	match _modal:
		"choose":
			if _pending_bomb.is_empty(): return
			var command: Dictionary = _pending_bomb.duplicate()
			_close_modal()
			_execute_interaction(command)
		"bomb", "action":
			var command: Dictionary = _pending_bomb.duplicate()
			_close_modal()
			var result: Dictionary = _session.perform(command)
			_sound.play_result(result)
			_status.text = "动作已完成，落下与危险已结算，可撤销。" if result.accepted else "动作未执行，请重新选择。"
			if result.accepted and result.get("events", []).any(func(e: Dictionary) -> bool: return e.get("type") == "element_conflict"):
				_status.text = "火冰同时作用，热冷相消：对应格保持原状。先移开一方。"
			_refresh()
			session_updated.emit(_session)
		"failed": _undo()
		"error": _load_level()
		"pause": _toggle_pause()
		"completed":
			if campaign_mode:
				navigation_requested.emit("finish" if final_level else "next")
			else:
				_undo()
		"hint":
			_close_modal()
			_refresh()
		"restart":
			_session.restart()
			_hint_index = 0
			_close_modal()
			_status.text = "已重开：先观察目标位置。"
			_refresh()
			session_updated.emit(_session)

func _modal_secondary() -> void:
	match _modal:
		"bomb", "action", "choose":
			_close_modal()
			_refresh()
		"failed": _request_restart()
		"pause":
			_request_restart()
		"completed":
			if campaign_mode:
				_undo()
			else:
				_request_restart()
		"restart":
			var previous: String = _return_modal
			_close_modal()
			_refresh()
			if previous == "pause":
				_toggle_pause()
		"hint":
			_show_hint()

func show_save_status(message: String) -> void:
	_retry_button.visible = not message.is_empty()
	if not message.is_empty():
		_status.text = "进度尚未保存：" + message

func _show_hint() -> void:
	if not _loaded or _session.state.completed:
		return
	_session.used_hint = true
	var metadata: Dictionary = _session.definition.get("metadata", {})
	var hints: Array = metadata.get("hints", [])
	var shown_hint: int = mini(_hint_index, maxi(hints.size() - 1, 0)) + 1
	var text: String = "站在箱子的背后，一次推动一格；可随时撤销。"
	if not hints.is_empty():
		text = str(hints[mini(_hint_index, hints.size() - 1)])
		_hint_index = mini(_hint_index + 1, hints.size() - 1)
	_show_modal("hint", "关卡提示 · %d/%d" % [shown_hint, maxi(hints.size(), 1)], text + "\n\n提示针对初始布局，当前局面可能需要先撤销。", "返回作业", "再看一条")
	session_updated.emit(_session)


func _change_camera(turns: int) -> void:
	if _loaded and _modal.is_empty():
		_board.rotate_camera(turns)

func _toggle_top_view() -> void:
	if _loaded and _modal.is_empty():
		_board.set_top_view(not _board.top_view)

func _reset_camera() -> void:
	if _loaded and _modal.is_empty():
		_board.reset_camera()

func _toggle_walls() -> void:
	if _loaded and _modal.is_empty():
		_board.set_cutaway_walls(not _board.cutaway_walls)

func _update_camera_guide() -> void:
	if _camera_guide == null:
		return
	var names: Dictionary = {"U": "北", "D": "南", "L": "西", "R": "东"}
	_walls_button.text = "完整墙 B" if _board.cutaway_walls else "剖切墙 B"
	_camera_guide.text = "画面方向对应地图：\n↑ %s   ↓ %s   ← %s   → %s" % [names[_board.screen_direction("U")], names[_board.screen_direction("D")], names[_board.screen_direction("L")], names[_board.screen_direction("R")]]


func _toggle_help() -> void:
	_help_details.visible = not _help_details.visible
	_help_toggle.text = "收起操作与图例 －" if _help_details.visible else "操作与图例 ＋"
