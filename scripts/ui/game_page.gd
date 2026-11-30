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
const Predictor = preload("res://scripts/ui/command_preview.gd")
const Guide = preload("res://scripts/ui/tutorial_guide.gd")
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
var final_action_label: String = "完成本章"
var demo_mode: bool = false
var editor_mode: bool = false
var chapter_title: String = "第一章 · 仓库作业"
var demo_title: String = "自由练习"
var _statistics_details: Label
var _save_warning: Label
var _inspection_card: PanelContainer
var _inspection_title: Label
var _inspection_body: Label
var _goal_progress: Label
var _drawer_backdrop: ColorRect
var _drawer_panel: PanelContainer
var _camera_panel: VBoxContainer
var _predictor := Predictor.new()
var _prediction_active: bool = false
var _previous_status: String = ""
var _guide := Guide.new()
var _tutorial_button: Button
var _tutorial_skipped: bool = false
var _rules_review: bool = false
var _rule_card: PanelContainer
var _controls_hint: Label
var _quick_controls: Label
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
var _rules_intro: Label
var _rule_title: Label
var _lesson: Label
var _lesson_details: Label
var _walls_button: Button
var _help_details: VBoxContainer
var _help_toggle: Button
var _facing: String = "U"
var _sound: AudioStreamPlayer
var _play_content: Control
var _modal_caption: Label
var _modal_divider: HSeparator
var _context_hint: Label

func _ready() -> void:
	_sound = Feedback.new()
	add_child(_sound)
	_build_ui()
	get_window().focus_exited.connect(_on_focus_exited)
	_load_level()

func _build_ui() -> void:
	theme = UiStyle.create_theme()
	var background := ColorRect.new()
	background.color = Color("111d26")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	_play_content = margin
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 16)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	var header_card: PanelContainer = _hud_panel(column, Color("192c38"), Color("476071"), 12, 4)
	header_card.add_child(header)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 2)
	header.add_child(identity)
	_label(identity, "关卡编辑器 · 试玩" if editor_mode else (demo_title if demo_mode else chapter_title), 15, Color("efba62"))
	_title = _label(identity, "", 24)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var stats_card: PanelContainer = _hud_panel(header, Color("11232e"), Color("354b5a"), 14, 2)
	_stats = _label(stats_card, "移动 0 / 推动 0", 18, Color("efcf98"))
	_stats.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats.custom_minimum_size.x = 200
	var objective := HBoxContainer.new()
	objective.custom_minimum_size.y = 32
	objective.add_theme_constant_override("separation", 16)
	column.add_child(objective)
	var goal_card: PanelContainer = _hud_panel(objective, Color("18352f"), Color("427c6c"), 10, 2)
	_goal_progress = _label(goal_card, "目标 0 / 0", 18, Color("a5ead4"))
	_goal_progress.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_match_hint = _label(objective, "", 18, Color("91dfc6"))
	_match_hint.hide()
	_lesson = _label(objective, "", 18)
	_lesson.custom_minimum_size.y = 32
	_lesson.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lesson.clip_text = true
	_lesson.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lesson.tooltip_text = "本关完整规则可随时在“操作与图例”重看；解谜帮助请用“提示”。"
	_tutorial_button = _button(objective, "略过教学", func() -> void:
		_rules_review = not _rule_card.visible
		_tutorial_skipped = not _rules_review
		_refresh_guidance())
	_tutorial_button.add_theme_font_size_override("font_size",14)
	for button_state: String in ["normal","hover","pressed","disabled","focus"]:
		var compact: StyleBoxFlat = _tutorial_button.get_theme_stylebox(button_state,"Button").duplicate()
		compact.content_margin_top = 3
		compact.content_margin_bottom = 3
		_tutorial_button.add_theme_stylebox_override(button_state,compact)
	_tutorial_button.tooltip_text = "打开或收起规则短卡；完整说明在操作与图例中。"
	_board = BoardView.new()
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_board)
	_inspection_card = PanelContainer.new()
	_inspection_card.custom_minimum_size.x = 290
	_inspection_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_inspection_card)
	var inspection_text := VBoxContainer.new()
	inspection_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspection_card.add_child(inspection_text)
	_inspection_title = _label(inspection_text,"",18,Color("efba62"))
	_inspection_body = _label(inspection_text,"",16)
	_inspection_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspection_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspection_body.custom_minimum_size.x = 260
	_inspection_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspection_card.hide()
	_board.inspected.connect(_show_inspection)
	_board.direction_previewed.connect(_hover_prediction)

	var feedback_row := HBoxContainer.new()
	feedback_row.add_theme_constant_override("separation", 16)
	var footer_card: PanelContainer = _hud_panel(column, Color("172a36"), Color("354b5a"), 10, 4)
	var footer_column := VBoxContainer.new()
	footer_column.add_theme_constant_override("separation", 4)
	footer_card.add_child(footer_column)
	footer_column.add_child(feedback_row)
	_status = _label(feedback_row, "准备就绪：观察目标，再开始搬运。", 16)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_context_hint = _label(feedback_row, "", 17, Color("efba62"))
	_save_warning = _label(footer_column,"",16,Color("efba62"))
	_save_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_warning.max_lines_visible = 2
	_save_warning.hide()
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)
	footer_column.add_child(toolbar)
	_undo_button = _button(toolbar, "撤销 Z", _undo)
	_undo_button.theme_type_variation = "PrimaryButton"
	_restart_button = _button(toolbar, "重开 R", _request_restart)
	_pause_button = _button(toolbar, "暂停 Esc", _toggle_pause)
	_button(toolbar, "提示 H", _show_hint)
	_help_toggle = _button(toolbar, "操作与图例 ＋", _toggle_help)
	_button(toolbar, "观察地图", _toggle_observation)
	_retry_button = _button(toolbar, "重试保存", func() -> void: navigation_requested.emit("retry_save"))
	_retry_button.hide()
	_quick_controls = _label(toolbar, "方向移动 · Z 撤销", 15, Color("9aaebb"))
	_quick_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_controls.autowrap_mode = TextServer.AUTOWRAP_OFF
	_quick_controls.clip_text = true
	_quick_controls.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_quick_controls.custom_minimum_size.x = 110
	# 底栏按钮保留原命令与焦点行为，只压缩装饰留白。
	for node: Node in toolbar.get_children():
		if node is Button:
			for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
				var style: StyleBoxFlat = node.get_theme_stylebox(state, "Button").duplicate()
				style.content_margin_top = 8
				style.content_margin_bottom = 8
				node.add_theme_stylebox_override(state, style)
	# 独立浮层不参与主列最小尺寸；显示、收起与文本换行均不改变棋盘。
	_rule_card = PanelContainer.new()
	add_child(_rule_card)
	_rule_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_rule_card.offset_left = -376
	_rule_card.offset_right = -24
	_rule_card.offset_top = 118
	_rule_card.offset_bottom = 300
	_rule_card.add_theme_stylebox_override("panel", UiStyle.panel(Color("1b3040"), 12))
	var rule_column := VBoxContainer.new()
	_rule_card.add_child(rule_column)
	var rule_header := HBoxContainer.new()
	rule_column.add_child(rule_header)
	_rule_title = _label(rule_header, "规则说明", 16, Color("efba62"))
	_rule_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rule_title.clip_text = true
	_rule_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var dismiss_rules: Button = _button(rule_header, "略过 ×", func() -> void:
		_tutorial_skipped = true
		_rules_review = false
		_refresh_guidance())
	dismiss_rules.add_theme_font_size_override("font_size", 14)
	dismiss_rules.focus_mode = Control.FOCUS_ALL
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var compact: StyleBoxFlat = dismiss_rules.get_theme_stylebox(state, "Button").duplicate()
		compact.content_margin_top = 3
		compact.content_margin_bottom = 3
		dismiss_rules.add_theme_stylebox_override(state, compact)
	var rule_scroll := ScrollContainer.new()
	rule_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rule_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rule_column.add_child(rule_scroll)
	_rules_intro = _label(rule_scroll, "", 18)
	_rules_intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rule_card.hide()
	resized.connect(_adapt_guidance_card)
	_adapt_guidance_card()
	# 抽屉覆盖在棋盘上，不改变棋盘取景；遮罩隔离鼠标与键盘输入。
	_drawer_backdrop = ColorRect.new()
	_drawer_backdrop.color = Color(0.03,0.07,0.10,0.25)
	add_child(_drawer_backdrop)
	_drawer_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer_panel = PanelContainer.new()
	_drawer_backdrop.add_child(_drawer_panel)
	_drawer_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_drawer_panel.offset_left = -352
	_drawer_panel.offset_right = -16
	_drawer_panel.offset_top = 80
	_drawer_panel.offset_bottom = -80
	var drawer_column := VBoxContainer.new()
	_drawer_panel.add_child(drawer_column)
	_button(drawer_column, "关闭 ×  /  Esc", _close_drawer)
	var drawer_scroll := ScrollContainer.new()
	drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	drawer_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer_column.add_child(drawer_scroll)
	var drawer_body := VBoxContainer.new()
	drawer_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_scroll.add_child(drawer_body)
	_help_details = VBoxContainer.new()
	_help_details.add_theme_constant_override("separation", 12)
	drawer_body.add_child(_help_details)
	_label(_help_details, "操作与规则", 22, Color("efba62"))
	_lesson_details = _label(_help_details, "", 17, Color("91dfc6"))
	_lesson_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lesson_details.custom_minimum_size.x = 280
	_controls_hint = _label(_help_details, "", 17)
	_controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls_hint.custom_minimum_size.x = 280
	_statistics_details = _label(_help_details,"",16,Color("9aaebb"))
	_statistics_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_statistics_details.custom_minimum_size.x = 280
	_label(_help_details, TEXT.legend, 16)
	_rewind_button = _button(_help_details, "回退关键动作 X", _rewind)
	_camera_panel = VBoxContainer.new()
	_camera_panel.add_theme_constant_override("separation", 12)
	drawer_body.add_child(_camera_panel)
	_label(_camera_panel, "观察地图", 22, Color("efba62"))
	_label(_camera_panel,"下一步预览（只观察）",16)
	var preview_row := HBoxContainer.new()
	_camera_panel.add_child(preview_row)
	for direction: String in ["U","D","L","R"]:
		var symbol: String = {"U":"↑","D":"↓","L":"←","R":"→"}[direction]
		_button(preview_row,symbol,func() -> void:
			_close_drawer()
			_preview_direction(_board.screen_direction(direction)))

	var turns := HBoxContainer.new()
	_camera_panel.add_child(turns)
	_button(turns, "左转 [", func() -> void: _change_camera(-1))
	_button(turns, "右转 ]", func() -> void: _change_camera(1))
	var modes := HBoxContainer.new()
	_camera_panel.add_child(modes)
	_button(modes, "俯视 V", _toggle_top_view)
	_button(modes, "复位 C", _reset_camera)
	_walls_button = _button(_camera_panel, "完整墙 B", _toggle_walls)
	_camera_guide = _label(_camera_panel, "", 16, Color("95a9b6"))
	_camera_guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_camera_guide.custom_minimum_size.x = 280
	_board.camera_changed.connect(_update_camera_guide)
	_drawer_backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and not _drawer_panel.get_global_rect().has_point(event.global_position):
			_close_drawer()
			_drawer_backdrop.accept_event())
	for control: Node in _drawer_panel.find_children("*","Button",true,false): control.focus_mode = Control.FOCUS_ALL
	_close_drawer()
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
	dialog.add_theme_constant_override("separation", 16)
	var modal_card := PanelContainer.new()
	modal_card.add_theme_stylebox_override("panel", UiStyle.panel(Color("1b3040"), 26))
	center.add_child(modal_card)
	modal_card.add_child(dialog)
	_modal_caption = _label(dialog, "", 14, Color("91dfc6"))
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
	_modal_divider = HSeparator.new()
	dialog.add_child(_modal_divider)
	_navigation_row = HBoxContainer.new()
	_navigation_row.add_theme_constant_override("separation", 10)
	dialog.add_child(_navigation_row)
	_replay_button = _button(_navigation_row, "重玩本关", _request_restart)
	var select_button: Button = _button(_navigation_row, "返回选关", func() -> void: navigation_requested.emit("select"))
	select_button.visible = not editor_mode
	_button(_navigation_row, "返回编辑器" if editor_mode else "返回主菜单", func() -> void: navigation_requested.emit("menu"))
	for button: Node in _overlay.find_children("*", "Button", true, false):
		button.focus_mode = Control.FOCUS_ALL
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay.hide()

# 局部 HUD 容器不改共享主题；装饰背景不截获棋盘/按钮输入。
func _hud_panel(parent: Node, fill: Color, border: Color, horizontal: int, vertical: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = UiStyle.panel(fill, horizontal)
	style.border_color = border
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel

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
	var rules: PackedStringArray = Guide.rules_for(_session.definition)
	_lesson_details.text = "把所有货箱送到对应目标。" if rules.is_empty() else "本关规则（随时重看）\n• " + "\n• ".join(rules)
	_rules_review = not Guide.opening_for(_session.definition).is_empty() and int(_session.state.action_count) == 0
	# 经典首关用底部逐步提示入门，完整说明仍可手动重看，不占住小棋盘。
	if _session.definition.id == "boxworld_001": _rules_review = false
	_controls_hint.text = "方向键 / WASD 移动\nZ 撤销 · X 回退 · H 提示"
	if _session.definition.required_features.has("tagged_goals"):
		_controls_hint.text += "\n箱顶与目标图形相同才能归位\n错配可继续推，不会锁住箱子"
	if _session.definition.required_features.has("weighted_boxes"):
		var strength: int = int(_session.definition.actors[0].base_strength)
		_controls_hint.text += "\n当前搬运力量 %d · 普通箱重1 / 重箱重2\n力量不足时借用机关；胶组需整体运输" % strength
	if _session.definition.required_features.has("contextual_climbing"):
		_controls_hint.text += "\n固定挡块前按方向登箱顶\n墙梯沿标示方向进入 · E 仅机关"
	elif _session.definition.required_features.has("voxel_height"):
		_controls_hint.text += "\n台地自动攀上 · E 交互"
	if _session.definition.required_features.has("explicit_controls"):
		_controls_hint.text += "\n站到图标操作位按 E\nEnter确认影响预览 · Esc取消"
	if int(_session.definition.initial_inventory.get(_session.definition.active_actor_id, {}).get("wall_bomb", 0)) > 0:
		_controls_hint.text += "\n消耗道具前自动预览"
	if _session.definition.required_features.has("magnetic_tools"):
		_controls_hint.text += "\n磁体只移动3格射线内最近的金属箱"
	if _session.definition.required_features.has("ice_elements"):
		_controls_hint.text += "\n❄冰箱冻结相邻水格，进入冻面会滑行\n火冰同格作用相消，先移开一方"
	if _session.definition.required_features.has("fire_elements"):
		_controls_hint.text += "\n♨火箱面接触融化冰障\n失去支撑的货物随后下落，可撤销"
	if _session.definition.required_features.has("water_elements"):
		_controls_hint.text += "\n≈水箱接触岩浆冷却成石台\n水箱不消耗 · 普通箱勿碰岩浆"
	if _session.definition.required_features.has("impact_breaking"):
		_controls_hint.text += "\n弹射/下落可撞碎标记支撑\n普通走路或推箱不会撞碎"
	if _session.definition.required_features.has("glue_boxes"):
		_controls_hint.text += "\n操作位E连接/解胶，Enter确认预览\n绿色连带是组合，按总重量运输" if _session.definition.required_features.has("explicit_controls") else "\n胶台旁E预览连接/解胶\n绿色连带是组合，按总重量运输"
	if _session.definition.required_features.has("portal_tiles"):
		_controls_hint.text += "\n同编号双环相连 · 出口占用则拒绝\n进入后传送一次，原动作可撤销"
	if _session.definition.required_features.has("ice_floors"):
		_controls_hint.text += "\n蓝色晶纹为冰面：沿原方向滑行\n障碍前或普通地面刹停"
	if _session.definition.required_features.has("spring_walls"):
		_controls_hint.text += "\n弹簧箭头为运输方向\n操作位E预览，Enter确认" if _session.definition.required_features.has("explicit_controls") else "\n弹簧箭头为运输方向\nE预览落点，再E执行"
	if _session.definition.required_features.has("hazard_jets"):
		_controls_hint.text += "\n危险动作自动预览"
	_title.text = "%02d  /  %s" % [level_number, str(_session.definition.get("title", "第一份货"))]
	if str(_session.definition.id).begins_with("boxworld_"): _title.text = str(_session.definition.title)
	_quick_controls.text = "方向移动 / 推箱 · Z 撤销\n操作位 E · 预览确认 Enter" if _session.definition.required_features.has("explicit_controls") else "方向移动 / 推箱 · Z 撤销\nR 重开 · Esc 暂停"
	if _session.definition.required_features.has("automatic_mechanisms"):
		var has_bomb_point: bool = _session.definition.get("stations", []).any(func(station: Dictionary) -> bool: return station.action == "wall_bomb")
		_controls_hint.text = "方向键 / WASD 移动、推箱\n箱后固定挡块阻挡时，朝箱子方向攀登\n墙梯沿标示方向进入\nZ 撤销 · R 重开 · Esc 暂停"
		if has_bomb_point: _controls_hint.text += "\n爆破点 E 直接引爆"
		_quick_controls.text = "方向移动 / 自动机关 · Z 撤销\n" + ("爆破点 E 直接引爆" if has_bomb_point else "R 重开 · Esc 暂停")
	if str(_session.definition.id).begins_with("c01_"):
		_controls_hint.text = "方向键 / WASD：移动、推箱\n箱子只能推，不能拉\nZ 撤销 · R 重开 · Esc 暂停\nH 查看分级提示"
	_quick_controls.text = _quick_controls.text.replace("\n", " · ")
	var key_summary: String = _quick_controls.text
	_controls_hint.text += "\n鼠标指向物块或机关：查看说明"
	if _session.definition.required_features.has("automatic_mechanisms"):
		var bomb_point: bool = _session.definition.get("stations", []).any(func(station: Dictionary) -> bool: return station.action == "wall_bomb")
		_quick_controls.text = "爆破点 E · 鼠标指向看说明" if bomb_point else "鼠标指向：查看物块 / 机关"
	elif str(_session.definition.id).begins_with("c01_"):
		_quick_controls.text = "鼠标指向物块可看说明"
	_quick_controls.tooltip_text = key_summary + "\n鼠标指向物块或机关可查看说明。"
	_close_modal()
	_refresh()

func _refresh(result: Dictionary = {}, command: Dictionary = {}) -> void:
	_inspection_card.hide()
	_clear_prediction(false)
	_board.display(_session.definition, _session.state)
	_refresh_context()
	_update_camera_guide()
	_refresh_guidance(result,command)
	var state: Dictionary = _session.state
	_match_hint.visible = _session.definition.required_features.has("tagged_goals")
	if _match_hint.visible:
		_match_hint.text = "已配对 %d / %d" % [GoalRules.matched_count(_session.definition, state), _session.definition.goals.size()]
	_goal_progress.visible = not _match_hint.visible
	_goal_progress.text = "目标 %d / %d" % [GoalRules.matched_count(_session.definition,state),_session.definition.goals.size()]
	_stats.text = "移动 %d / 推动 %d" % [state.move_count,state.push_count]
	_statistics_details.text = "总动作 %d\n移动 %d / 推动 %d\n道具使用 %d" % [state.action_count,state.move_count,state.push_count,state.item_use_count]
	var timers: Array[int] = []
	for group: Dictionary in state.get("glue_groups", {}).values():
		if group.has("turns_left"): timers.append(int(group.turns_left))
	if not timers.is_empty():
		timers.sort()
		_stats.text += "   /   胶余%d回合" % timers[0]
		if timers.size() > 1: _stats.text += "（%d组）" % timers.size()
	if state.has("power_boost"):
		_stats.text += " / 强化补给 %d · %s" % [state.inventory[state.active_actor_id].power_charge, "已强化" if state.power_boost[state.active_actor_id] else "未强化"]
	if _session.definition.required_features.has("voxel_collapse"):
		_stats.text += "   /   炸墙 %d" % int(state.get("inventory", {}).get(state.active_actor_id, {}).get("wall_bomb", 0))
	_set_toolbar_disabled(false)
	_undo_button.disabled = int(state.action_count) == 0 or _modal != ""
	_rewind_button.disabled = not _session.history.any(func(entry: Dictionary) -> bool: return entry.key_action) or _modal != ""
	if bool(state.completed):
		var primary: String = (final_action_label if final_level else "下一关") if campaign_mode else "撤销最后一步 Z"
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
	# 系统/编辑组合键不能被当成WASD或重开；保留常用Ctrl+Z撤销别名。
	if key.alt_pressed or key.meta_pressed or (key.ctrl_pressed and (code != KEY_Z or key.shift_pressed)):
		get_viewport().set_input_as_handled()
		return
	if _drawer_backdrop.visible:
		if code == KEY_ESCAPE:
			_close_drawer()
			get_viewport().set_input_as_handled()
		elif code not in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_TAB,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			get_viewport().set_input_as_handled()
		return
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
		elif code == KEY_ENTER or code == KEY_KP_ENTER or (code == KEY_E and not _session.definition.required_features.has("explicit_controls") and _modal in ["bomb", "action", "choose"]):
			var focused: Control = get_viewport().gui_get_focus_owner()
			if code == KEY_E: _modal_primary()
			elif focused is Button and _overlay.is_ancestor_of(focused): focused.pressed.emit()
			else: _modal_primary()
		elif code == KEY_TAB or (code in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT] and _modal != "choose"):
			_cycle_modal_focus(-1 if key.shift_pressed or code in [KEY_UP, KEY_LEFT] else 1)
		elif code == KEY_SPACE:
			var focused: Control = get_viewport().gui_get_focus_owner()
			if focused is Button and _overlay.is_ancestor_of(focused): focused.pressed.emit()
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
	var before: Dictionary = _session.state
	var result: Dictionary = _session.perform(command)
	var messages: Dictionary = {"insufficient_strength": "箱子重量超过搬运力量，请借助机关或换运输路线。", "group_requires_transport": "胶组合需要整体运输，请解胶或使用足够承载的弹簧。", "history_full": "本局操作已达上限，请撤销或重开。", "group_too_heavy": "组合总重量超过搬运力量，先解胶或使用足够承载的弹簧。", "glued_box": "箱子已固定，请先使用拆胶面。", "blocked_portal_exit": "传送出口被占用，先清出落点；这次动作未执行。", "blocked_box": "箱后空间不足，无法推动。", "loaded_box": "箱上有物体，请先移开上方对象。", "unclimbable_wall": "墙不能登顶，请使用台地、箱子或落石。", "blocked_climb": "攀爬路径或落脚格被阻挡。"}
	for reason: String in ["fell_out", "crushed", "lava_contact", "hazard_contact", "invalid_landing", "automatic_cycle", "automatic_budget"]:
		messages[reason] = "前方无法安全通过；本步未执行。"
	if _session.definition.required_features.has("contextual_climbing"):
		messages["blocked_box"] = "箱后只有固定实心挡块才可登顶；请检查净空。"
		messages["unclimbable_wall"] = "墙顶需要明确梯面，沿梯面方向进入。"
	_status.text = "动作已完成，随时可以撤销。" if result.accepted else str(messages.get(result.reason, "此方向无法通行；箱后有固定挡块时可登顶，墙需梯面。" if _session.definition.required_features.has("contextual_climbing") else "此方向无法通行，请换个方向。"))
	_present_result(before,result)
	_refresh(result,command)
	if result.accepted: session_updated.emit(_session)

func _present_result(before: Dictionary, result: Dictionary) -> void:
	var arrivals: int = Feedback.goal_arrivals(_session.definition,before,_session.state) if result.get("accepted",false) else 0
	_sound.play_result(result,arrivals)
	var matched: int = GoalRules.matched_count(_session.definition,_session.state) if arrivals > 0 else 0
	var message: String = Feedback.result_message(result,arrivals,matched,_session.definition.goals.size())
	if not message.is_empty(): _status.text = message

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
			if _session.definition.required_features.has("automatic_mechanisms"):
				var bomb_point: bool = _session.definition.get("stations", []).any(func(station: Dictionary) -> bool: return station.action == "wall_bomb")
				hint = "E 只在标记的爆破点使用；其他机关自动触发，指向可看条件。" if bomb_point else "机关按接触或位置自动触发，无需按 E；指向机关可看条件。"
			elif str(_session.definition.id).begins_with("c01_"):
				hint = "本关只需方向移动和推箱；Z 可以撤销。"
			_status.text = "附近没有可交互目标。" if hint.is_empty() else hint
			return
		_show_modal("choose", "选择交互目标", "按方向键选择相邻目标，再按E执行；Esc取消。", "交互 E", "取消 Esc")
		_pending_bomb = {}
		for candidate: Dictionary in candidates:
			if candidate.command.type == "power_push":
				_pending_bomb = candidate.command.duplicate()
				_modal_body.text = "已选择自身：强化搬运。E预览；方向键选择邻格，Tab选择按钮；Esc取消。"
			var choice := Button.new()
			choice.text = candidate.label
			_modal_body.get_parent().add_child(choice)
			choice.set_meta("power_choice", true)
			choice.pressed.connect(func() -> void:
				var chosen: Dictionary = candidate.command.duplicate()
				_close_modal()
				_execute_interaction(chosen))
		_board.show_context_target(null)
		return
	_execute_interaction(selected.command)

func _select_interaction(direction: String) -> void:
	for candidate: Dictionary in Controls.interactions(_session.definition, _session.state):
		if candidate.command.get("direction", "") == direction:
			_pending_bomb = candidate.command.duplicate()
			_modal_body.text = "已选择：%s\n按E执行，方向键可换目标，Esc取消。" % candidate.label
			_board.show_context_target(candidate.target)
			return

func _execute_interaction(command: Dictionary) -> void:
	if _session.definition.required_features.has("automatic_mechanisms"):
		_attempt(command)
		return
	if command.type == "operate":
		var trial: Dictionary = GameSession.Rules.apply_command(_session.definition, _session.state, command)
		if trial.accepted and (trial.state.failed or trial.state.item_use_count > _session.state.item_use_count): _preview_action(command)
		else: _attempt(command)
		return
	if command.has("direction"): _facing = command.direction
	if command.type == "wall_bomb": _preview_bomb(command.direction)
	elif command.type in ["spring", "glue", "magnet", "power_push"]: _preview_action(command)
	else: _attempt(command)

var _pending_station_hash: String = ""

func _preview_action(command: Dictionary) -> void:
	var trial: Dictionary = GameSession.Rules.apply_command(_session.definition, _session.state, command)
	if not trial.accepted:
		_status.text = {"no_power_charge":"强化补给不足。", "already_boosted":"已经强化，增益等待重推消耗。", "power_not_permitted":"本关未授予强化许可。"}.get(trial.reason, "该动作不可执行。")
		_refresh()
		return
	var broken_cells: Array[Vector3i] = []
	for event: Dictionary in trial.events:
		if event.type == "voxel_destroyed": broken_cells.append(event.position)
	_board.set_break_preview(broken_cells)
	_board.display(_session.definition, trial.state)
	_board.show_context_target(null)
	if command.type == "power_push":
		_status.text = "强化消耗1份补给；下一次成功重推消耗增益。"
	if command.type == "magnet":
		for event: Dictionary in trial.events:
			if event.get("type") == "box_moved": _board.show_context_target(event.to)
	_board.face_actor(_session.state.active_actor_id, _facing)
	_pending_bomb = command
	if command.type == "operate":
		_pending_station_hash = GameSession.Rules.fingerprint(_session.state)
		_show_modal("action", "操作位影响预览", "棋盘显示操作后的局面。此操作会消耗道具，或让角色遇险。\nEnter确认，Esc取消。", "确认 Enter", "取消 Esc")
		return
	if command.type == "power_push":
		_show_modal("action", "强化搬运预览", "消耗1份强化补给，角色不移动。\n下一次成功推动重箱时消耗增益。\n走路、轻推和无效操作保留增益。\n%s\nE确认，Esc取消。" % ("警告：执行后会失败！" if trial.state.failed else "执行后搬运员安全。"), "确认 E", "取消 Esc")
		return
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
	_refresh({}, {"type":"undo"})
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
	_show_modal("restart", "重新开始本关？", "本局进度将重置，已通关成绩保留。\n选择确认重开，或按 Esc 取消。", "确认重开", "取消 Esc")

func _toggle_pause() -> void:
	if _modal == "pause":
		_close_modal()
		_refresh()
	elif _loaded and _modal == "":
		_show_modal("pause", "作业已暂停", "歇一会儿，再继续搬运。\nEsc 恢复 · Tab 切换按钮 · Enter 选择", "继续作业", "重开本关")

func _on_focus_exited() -> void:
	if _loaded and _modal == "":
		_toggle_pause()

func _show_modal(kind: String, title: String, body: String, primary: String, secondary: String) -> void:
	_close_drawer()
	_clear_prediction()
	_inspection_card.hide()
	_board.set_guidance(null)
	_lesson.text = ""
	_rule_card.hide()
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
	_modal_divider.visible = _navigation_row.visible
	_replay_button.visible = kind == "completed"
	_modal_title.text = title
	_modal_body.text = body
	_primary_button.text = primary
	_secondary_button.text = secondary
	_secondary_button.visible = not secondary.is_empty()
	_modal_caption.text = {"pause":"稍作休息", "restart":"重新尝试", "hint":"解谜帮助", "completed":"挑战完成", "failed":"再试一次"}.get(kind, "作业提示")
	_overlay.show()
	_play_content.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_play_content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_set_toolbar_disabled(true)
	_primary_button.grab_focus()

func _close_modal() -> void:
	for child: Node in _modal_body.get_parent().get_children():
		if child.has_meta("power_choice"): child.queue_free()
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null and _overlay.is_ancestor_of(focused): focused.release_focus()
	_modal = ""
	_overlay.hide()
	_play_content.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_play_content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_pending_bomb = {}
	_board.set_break_preview([])
	if _loaded:
		_board.display(_session.definition, _session.state)

# 输入层主动循环可见按钮；避免 Tab/方向键越过弹层落到教学或工具栏。
func _cycle_modal_focus(step: int) -> void:
	var buttons: Array[Button] = []
	for node: Node in _overlay.find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and not node.disabled: buttons.append(node)
	if buttons.is_empty(): return
	var index: int = buttons.find(get_viewport().gui_get_focus_owner())
	buttons[posmod(index + step, buttons.size())].grab_focus()

func _modal_primary() -> void:
	match _modal:
		"choose":
			if _pending_bomb.is_empty(): return
			var command: Dictionary = _pending_bomb.duplicate()
			_close_modal()
			_execute_interaction(command)
		"bomb", "action":
			var command: Dictionary = _pending_bomb.duplicate()
			if command.get("type") == "operate" and _pending_station_hash != GameSession.Rules.fingerprint(_session.state):
				_close_modal()
				_status.text = "局面已变化，请重新预览操作位。"
				_refresh()
				return
			_close_modal()
			var before: Dictionary = _session.state
			var result: Dictionary = _session.perform(command)
			_status.text = "动作已完成，落下与危险已结算，可撤销。" if result.accepted else "动作未执行，请重新选择。"
			_present_result(before,result)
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
			_guide.reset()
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
	_save_warning.visible = not message.is_empty()
	_save_warning.text = "进度尚未保存：" + message
	_save_warning.tooltip_text = _save_warning.text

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
		_clear_prediction()
		_board.rotate_camera(turns)

func _toggle_top_view() -> void:
	if _loaded and _modal.is_empty():
		_clear_prediction()
		_board.set_top_view(not _board.top_view)

func _reset_camera() -> void:
	if _loaded and _modal.is_empty():
		_clear_prediction()
		_board.reset_camera()

func _toggle_walls() -> void:
	if _loaded and _modal.is_empty():
		_clear_prediction()
		_board.set_cutaway_walls(not _board.cutaway_walls)

func _update_camera_guide() -> void:
	if _camera_guide == null:
		return
	_inspection_card.hide()
	var names: Dictionary = {"U": "北", "D": "南", "L": "西", "R": "东"}
	_walls_button.text = "完整墙 B" if _board.cutaway_walls else "剖切墙 B"
	_camera_guide.text = "画面方向对应地图：\n↑ %s   ↓ %s   ← %s   → %s" % [names[_board.screen_direction("U")], names[_board.screen_direction("D")], names[_board.screen_direction("L")], names[_board.screen_direction("R")]]


func _hover_prediction(direction: String) -> void:
	if not _modal.is_empty() or _drawer_backdrop.visible: return
	if direction.is_empty(): _clear_prediction(); return
	_preview_direction(direction)

func _preview_direction(direction: String) -> void:
	if not _loaded or not _modal.is_empty() or _session.state.completed: return
	var command: Dictionary = Controls.movement(_session.definition,_session.state,direction)
	var started: int = Time.get_ticks_usec()
	var report: Dictionary = _predictor.inspect(_session.definition,_session.state,command)
	if Time.get_ticks_usec()-started > 120000:
		report.status = "unavailable"
		report.paths = []
	if not _prediction_active: _previous_status = _status.text
	_prediction_active = true
	_board.show_move_preview(report)
	if _retry_button.visible: return
	if report.status == "unavailable": _status.text = "暂时无法预测；可直接操作，按 Z 撤销。"
	elif not report.accepted: _status.text = "预览：" + str(Guide.REASONS.get(report.reason,"前方受阻，本步不会执行"))
	else:
		_status.text = "预览：空心框是最终落点；方向键执行，Z 撤销。"
		if report.paths.any(func(path: Dictionary) -> bool: return path.type == "box_moved"):
			_status.text = "预览：磁体会继续吸引金属箱，空心框是最终落点。"

func _clear_prediction(restore_status: bool = true) -> void:
	if _prediction_active and restore_status and not _retry_button.visible: _status.text = _previous_status
	_prediction_active = false
	_board.show_move_preview({})

func _show_inspection(details: Dictionary) -> void:
	if details.is_empty() or not _modal.is_empty() or _drawer_backdrop.visible:
		_inspection_card.hide()
		return
	_inspection_title.text = details.title
	_inspection_body.text = details.body
	var pointer: Vector2 = _board.get_local_mouse_position()
	_inspection_card.size = Vector2(290,0)
	_inspection_card.position = Vector2(12 if pointer.x > _board.size.x/2 else maxf(12,_board.size.x-_inspection_card.size.x-12),12)
	_inspection_card.show()

func _close_drawer() -> void:
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus != null and _drawer_panel.is_ancestor_of(focus): focus.release_focus()
	_drawer_backdrop.hide()
	_help_details.hide()
	_camera_panel.hide()
	_help_toggle.text = "操作与图例 ＋"

func _toggle_help() -> void:
	if _help_details.visible:
		_close_drawer()
		return
	_close_drawer()
	_clear_prediction()
	_inspection_card.hide()
	_help_details.show()
	_drawer_backdrop.show()
	(_drawer_panel.find_children("*","Button",true,false)[0] as Button).grab_focus()
	_help_toggle.text = "收起操作与图例 －"

func _toggle_observation() -> void:
	if _camera_panel.visible:
		_close_drawer()
		return
	_close_drawer()
	_clear_prediction()
	_inspection_card.hide()
	_camera_panel.show()
	_drawer_backdrop.show()
	(_drawer_panel.find_children("*","Button",true,false)[0] as Button).grab_focus()

func _adapt_guidance_card() -> void:
	if not is_instance_valid(_rule_card): return
	var compact: bool = (size.x if size.x > 0 else get_viewport_rect().size.x) < 1100
	_rule_card.offset_left = -304 if compact else -376
	_rules_intro.add_theme_font_size_override("font_size",16 if compact else 18)

func _refresh_guidance(result: Dictionary = {}, command: Dictionary = {}) -> void:
	_rule_title.text = Guide.heading_for(_session.definition)
	_rule_title.tooltip_text = _rule_title.text
	var opening: String = Guide.opening_for(_session.definition)
	var rules: PackedStringArray = Guide.rules_for(_session.definition)
	_rules_intro.text = opening if not opening.is_empty() else "\n".join(rules)
	_rule_card.visible = _rules_review and not _tutorial_skipped and not _rules_intro.text.is_empty() and _modal.is_empty()
	var card: Dictionary = _guide.present(_session.definition,_session.state,result,command)
	if card.concept == "blocked": _status.text = card.text
	var show_lesson: bool = not _tutorial_skipped and card.concept != "blocked" and _modal.is_empty()
	_lesson.text = card.text if show_lesson else ""
	_tutorial_button.text = "略过教学" if _rule_card.visible else "重看教学"
	_tutorial_button.visible = true
	_board.set_guidance(card.target if show_lesson and not str(card.text).is_empty() else null)
