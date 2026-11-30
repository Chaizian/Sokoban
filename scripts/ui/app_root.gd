extends Control
## 单机流程入口，页面不直接操作文件。

const MenuArt = preload("res://scripts/ui/menu_art.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const BackgroundSave = preload("res://scripts/services/background_session_save.gd")
const Session = preload("res://scripts/game/game_session.gd")
const GamePage = preload("res://scripts/ui/game_page.gd")
const EditorPage = preload("res://scripts/editor/editor_page.gd")
const LevelPreview = preload("res://scripts/ui/level_preview.gd")

@export var developer_tools: bool = false
@export var save_directory: String = "user://"
@export var catalog_path: String = "res://data/levels/catalog.json"
var _store: Store
var _main_store: Store
var _classic_store: Store
var _classic_mode: bool = false
var _classic_page: int = 0
var _classic_selected_index: int = -1
const CLASSIC_PAGE_SIZE: int = 20
var _screen: Control
var _game: GamePage
var _editor: Control
var _active_session: Session
var _active_index: int = -1
var _ready_ok: bool = false
var _warning: String = ""
var _settings_back: String = "menu"
var _page_name: String = ""
var _background_save: RefCounted
var _selection_grid: GridContainer
var _classic_preview: Control
var _classic_preview_title: Label
var _classic_preview_facts: Label
var _classic_preview_best: Label
var _save_timer: Timer
var _volume_timer: Timer
var _pending_volume: Dictionary = {}
var _last_selected_index: int = -1
var _settings_status: Label
var _settings_retry: Button
var _restore_job: RefCounted
var _quit_dialog: ConfirmationDialog
var _discard_on_exit: bool = false
# 恢复页无3D棋盘，给予更大软预算，避免长存档因每帧2ms被拉长到数十秒。
const RESTORE_SLICE_USEC: int = 12000
const RESTORE_COMMAND_LIMIT: int = 256

func _ready() -> void:
	_apply_ui_scale()
	get_window().size_changed.connect(_apply_ui_scale)
	_build_theme()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.timeout.connect(_save_in_background)
	add_child(_save_timer)
	_volume_timer = Timer.new()
	_volume_timer.one_shot = true
	_volume_timer.wait_time = 0.2
	_volume_timer.timeout.connect(_flush_volume)
	add_child(_volume_timer)
	_store = Store.new(save_directory, catalog_path)
	_main_store = _store
	var result: Dictionary = _store.load_all(false)
	_background_save = BackgroundSave.new(_store)
	_ready_ok = result.ok
	if not _ready_ok:
		_show_error("无法加载关卡目录", "\n".join(PackedStringArray(result.get("errors", []))))
		return
	_warning = _store.last_warning
	_apply_preferences()
	get_window().close_requested.connect(_on_close_requested)
	get_tree().auto_accept_quit = false
	_show_menu(_store.last_warning)

func _apply_ui_scale() -> void:
	# 小窗口使用真实逻辑空间，避免1280画布在960窗口把文字缩至75%。
	# 大窗口同比放大界面；只影响显示，不进入关卡状态或成绩身份。
	var physical: Vector2i = get_window().size
	var scale: float = maxf(1.0,minf(float(physical.x)/1280.0,float(physical.y)/720.0))
	var logical := Vector2i(roundi(physical.x/scale),roundi(physical.y/scale))
	if get_window().content_scale_size != logical: get_window().content_scale_size = logical
	if is_instance_valid(_selection_grid):
		_selection_grid.columns = 5 if _classic_mode else (3 if logical.x>=1120 else 2)
	if is_instance_valid(_screen):
		for content: Node in _screen.find_children("PageContent","VBoxContainer",true,false): content.custom_minimum_size.x=minf(900.0,maxf(320.0,logical.x-64.0))
		var classic_body: Control = _screen.find_child("ClassicSelectionBody",true,false)
		if classic_body != null: classic_body.custom_minimum_size.y = clampf(logical.y-280.0,248.0,400.0)
	_update_settings_status()

func _build_theme() -> void:
	theme = UiStyle.create_theme()
	var background := ColorRect.new()
	background.color = Color("111d26")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _clear_screen() -> void:
	if is_instance_valid(_quit_dialog):
		_quit_dialog.queue_free()
		_quit_dialog = null
	if _restore_job != null:
		_restore_job.cancel()
		_restore_job = null
	_flush_volume()
	if is_instance_valid(_screen):
		_screen.set_process_input(false)
		remove_child(_screen)
		_screen.queue_free()
	_game = null
	_editor = null
	_selection_grid = null
	_classic_preview = null
	_classic_preview_title = null
	_classic_preview_facts = null
	_classic_preview_best = null
	_settings_status = null
	_settings_retry = null
	_active_session = null
	_active_index = -1
	_screen = Control.new()
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _panel(title: String, subtitle: String, page_name: String) -> VBoxContainer:
	_clear_screen()
	_page_name = page_name
	var margin := MarginContainer.new()
	_screen.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16 if page_name == "classic_select" else 32)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	margin.add_child(scroll)
	var column := VBoxContainer.new()
	column.name="PageContent"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8 if page_name == "classic_select" else 12)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	column.custom_minimum_size.x = minf(900.0,maxf(320.0,size.x-64.0))
	column.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(column)
	if page_name != "classic_select": _label(column, "库洛推箱子", 14, Color("efba62"))
	_label(column, title, 28)
	_label(column, subtitle, 18)
	if not _warning.is_empty() and page_name != "settings":
		_label(column, "提示：" + _warning, 18, Color("efba62"))
	return column

func _label(parent: Node, text: String, size: int = 20, color: Color = Color("dce5eb")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _focus_later(control: Control) -> void:
	call_deferred("_focus_if_present",weakref(control))

func _focus_if_present(reference: WeakRef) -> void:
	var control: Control = reference.get_ref()
	if is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree(): control.grab_focus()

func _button(parent: Node, text: String, callback: Callable, disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 44
	button.disabled = disabled
	if text == "开始挑战":
		button.theme_type_variation = "PrimaryButton"
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _show_menu(notice: String = "") -> void:
	# 恢复页没有活跃会话；不要为返回菜单写盘或清掉刚产生的验证失败说明。
	if _page_name != "restore" and not _persist_active(): return
	if _classic_mode:
		_switch_store(_main_store, false)
	if not notice.is_empty(): _warning = notice
	_clear_screen()
	_page_name="menu"
	var margin := MarginContainer.new()
	_screen.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left","right"]: margin.add_theme_constant_override("margin_"+side,40)
	for side: String in ["top","bottom"]: margin.add_theme_constant_override("margin_"+side,24)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation",48)
	margin.add_child(layout)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x=360
	column.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation",6)
	layout.add_child(column)
	_label(column,"一格一步 · 体素解谜",14,Color("83cdb8"))
	_label(column,"库洛推箱子",36,Color("f2eadb"))
	_label(column,"挪动方块，为每只箱子找到归处。",17,Color("a5b7be"))
	var space := Control.new()
	space.custom_minimum_size.y=6
	column.add_child(space)
	var continuation: Dictionary = _store.resume_presence()
	var can_continue: bool = continuation.exists and continuation.index >= 0 and continuation.status != "invalid"
	var resume: Button = _button(column,"继续上次作业",_continue_game,not can_continue)
	if continuation.exists:
		var title: String = str(_store.entries[continuation.index].title) if continuation.index >= 0 else "未识别的关卡"
		_label(column,"上次记录："+title,14,Color("83bfb0"))
		if continuation.status == "invalid": _label(column,"这份记录暂时无法恢复，原文件已保留。",14,Color("efba62"))
	var start: Button = _button(column,"开始挑战",_start_game)
	resume.theme_type_variation="PrimaryButton" if can_continue else "Button"
	start.theme_type_variation="Button" if can_continue else "PrimaryButton"
	_button(column,"选择关卡",_show_select)
	_button(column,"经典模式",_enter_classic)
	_button(column,"关卡编辑器",_open_editor)
	_button(column,"设置",func() -> void: _show_settings("menu"))
	_button(column,"退出游戏",_on_close_requested)
	if not _warning.is_empty(): _label(column,_warning,14,Color("efba62"))
	if developer_tools: _build_development_menu(column)
	var card := PanelContainer.new()
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	layout.add_child(card)
	var inside := VBoxContainer.new()
	card.add_child(inside)
	_label(inside,"观察  /  尝试  /  再想一步",15,Color("8ebfb8"))
	var art := MenuArt.new()
	art.size_flags_vertical=Control.SIZE_EXPAND_FILL
	art.reduce_motion=bool(_store.settings.reduce_motion)
	inside.add_child(art)
	_label(inside,"推错也没关系。每一步都可以撤销。",16,Color("a5b7be"))
	_focus_later(resume if can_continue else start)

func _build_development_menu(column: VBoxContainer) -> void:
	var previews := VBoxContainer.new()
	previews.name = "ChapterPreviews"
	previews.visible = false
	_button(column, "第四章先行体验（展开 / 收起）", func() -> void: previews.visible = not previews.visible)
	column.add_child(previews)
	_button(previews, "第四章第一关 · 先行体验（不计主线进度）", func() -> void: _open_height_demo("chapter04_first_preview"))
	_button(previews, "第四章第二关 · 先行体验（不计主线进度）", func() -> void: _open_height_demo("chapter04_second_preview"))
	_button(previews, "第四章第三关 · 先行体验（不计主线进度）", func() -> void: _open_height_demo("chapter04_third_preview"))
	var demos := VBoxContainer.new()
	demos.name = "MechanismDemos"
	demos.visible = false
	_button(column, "机制演示（展开 / 收起）", func() -> void: demos.visible = not demos.visible)
	column.add_child(demos)
	_button(demos, "自动机关实验室（不保存进度）", func() -> void: _open_height_demo("automatic_mechanisms_demo"))
	_button(demos, "唯一E操作位 · 引爆与交付（不保存进度）", func() -> void: _open_height_demo("explicit_controls_demo"))
	_button(demos, "方向攀登 · 箱顶与墙梯面（不保存进度）", func() -> void: _open_height_demo("contextual_climbing_demo"))
	_button(demos, "高度玩法演示（不保存进度）", _open_height_demo)
	_button(demos, "支撑破坏演示（不保存进度）", func() -> void: _open_height_demo("collapse_demo"))
	_button(demos, "落石搭路演示（不保存进度）", func() -> void: _open_height_demo("rocks_demo"))
	_button(demos, "喷流遮挡演示（不保存进度）", func() -> void: _open_height_demo("jets_demo"))
	_button(demos, "弹簧运输演示（不保存进度）", func() -> void: _open_height_demo("spring_demo"))
	_button(demos, "冰面刹停演示（不保存进度）", func() -> void: _open_height_demo("ice_demo"))
	_button(demos, "传送出口演示（不保存进度）", func() -> void: _open_height_demo("portal_demo"))
	_button(demos, "粘胶组合演示（不保存进度）", func() -> void: _open_height_demo("glue_demo"))
	_button(demos, "组合材质接力演示（不保存进度）", func() -> void: _open_height_demo("group_surfaces_demo"))
	_button(demos, "限回合胶演示（不保存进度）", func() -> void: _open_height_demo("timed_glue_demo"))
	_button(demos, "磁力搬运演示（不保存进度）", func() -> void: _open_height_demo("magnet_demo"))
	_button(demos, "补给搬运演示（不保存进度）", func() -> void: _open_height_demo("power_resources_demo"))
	_button(demos, "图形配对演示（不保存进度）", func() -> void: _open_height_demo("tagged_goals_demo"))
	_button(demos, "重箱搬运演示（不保存进度）", func() -> void: _open_height_demo("weighted_boxes_demo"))
	_button(demos, "冰元素滑运演示（不保存进度）", func() -> void: _open_height_demo("freeze_demo"))
	_button(demos, "火元素融冰演示（不保存进度）", func() -> void: _open_height_demo("fire_demo"))
	_button(demos, "水元素造路演示（不保存进度）", func() -> void: _open_height_demo("water_demo"))
	_button(demos, "撞击坍塌演示（不保存进度）", func() -> void: _open_height_demo("impact_demo"))

func _show_select() -> void:
	if _classic_mode:
		_show_classic_select()
		return
	if not _persist_active(): return
	var column: VBoxContainer = _panel("选择关卡","从仓库出发，探索方块之间的更多可能。","select")
	_selection_grid=GridContainer.new()
	_selection_grid.columns=3 if size.x>=1120 else 2
	_selection_grid.add_theme_constant_override("h_separation",16)
	_selection_grid.add_theme_constant_override("v_separation",16)
	column.add_child(_selection_grid)
	var bodies: Dictionary = {}
	var selected_button: Button
	var preferred_index: int = _last_selected_index if _last_selected_index >= 0 and _store.is_unlocked(_last_selected_index) else _store.first_unfinished()
	for index: int in range(_store.entries.size()):
		var entry: Dictionary = _store.entries[index]
		if not bodies.has(entry.chapter_id):
			var panel := PanelContainer.new()
			panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_selection_grid.add_child(panel)
			var body := VBoxContainer.new()
			body.add_theme_constant_override("separation",10)
			panel.add_child(body)
			bodies[entry.chapter_id]=body
			_label(body,entry.chapter_title,20,Color("efc98d"))
			_label(body,"已完成 %d / %d" % [_completed_count(entry.chapter_id),_store.chapter_indices(entry.chapter_id).size()],14,Color("83bfb0"))
		var unlocked: bool = _store.is_unlocked(index)
		var status: String = "已完成" if _store.is_completed(index) else ("可挑战" if unlocked else "先完成上一关")
		var text: String = "%02d  %s\n%s  %s" % [index+1,entry.title,status,_store.best_label(index)]
		var button: Button = _button(bodies[entry.chapter_id],text,_open_level.bind(index),not unlocked)
		button.custom_minimum_size.y=72
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text=true
		button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		button.add_theme_font_size_override("font_size",16)
		button.tooltip_text=text
		if index == preferred_index: selected_button=button
	var back: Button = _button(column,"返回主菜单",_show_menu)
	_focus_later(selected_button if selected_button != null else back)

## 两个目录共用规则与存档服务，经典模式使用独立profile/resume目录。
func _switch_store(store: Store, classic: bool) -> void:
	if _background_save != null: _background_save.finish()
	_store = store
	_store.settings = _main_store.settings
	_classic_mode = classic
	_background_save = BackgroundSave.new(_store)

func _enter_classic() -> void:
	if not _persist_active(): return
	if _classic_store == null:
		_classic_store = Store.new(save_directory.path_join("classic_boxworld"), "res://data/levels/boxworld_catalog.json")
		var loaded: Dictionary = _classic_store.load_all(false)
		if not loaded.ok:
			_warning = "经典关卡暂时无法加载，请返回后重试。"
			_classic_store = null
			_show_menu()
			return
		var presence: Dictionary = _classic_store.resume_presence()
		if presence.exists and presence.index >= 0 and presence.status != "invalid":
			_classic_page = presence.index / CLASSIC_PAGE_SIZE
			_classic_selected_index = presence.index
	_clear_screen()
	_switch_store(_classic_store, true)
	_warning = _classic_store.last_warning
	_show_classic_select()

func _show_classic_select(page: int = -1) -> void:
	if not _persist_active(): return
	var page_count: int = maxi(1,ceili(float(_store.entries.size())/CLASSIC_PAGE_SIZE))
	if page >= 0: _classic_page = clampi(page,0,page_count-1)
	var column: VBoxContainer = _panel("经典模式 · BoxWorld", "100关原顺序收录 · 已完成 %d / 100" % _completed_count(), "classic_select")
	var presence: Dictionary = _store.resume_presence()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation",8)
	column.add_child(tabs)
	for number: int in range(page_count):
		var tab: Button = _button(tabs,"%02d—%02d" % [number*CLASSIC_PAGE_SIZE+1,mini((number+1)*CLASSIC_PAGE_SIZE,_store.entries.size())],_show_classic_select.bind(number))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.button_pressed = number == _classic_page
		tab.theme_type_variation = "PrimaryButton" if number == _classic_page else "Button"
	var body := HBoxContainer.new()
	body.name = "ClassicSelectionBody"
	body.custom_minimum_size.y = clampf(size.y-280.0,248.0,400.0)
	body.add_theme_constant_override("separation",16)
	column.add_child(body)
	_selection_grid = GridContainer.new()
	_selection_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selection_grid.columns = 5
	_selection_grid.add_theme_constant_override("h_separation",8)
	_selection_grid.add_theme_constant_override("v_separation",8)
	body.add_child(_selection_grid)
	var preview_card := PanelContainer.new()
	preview_card.custom_minimum_size.x = 240
	preview_card.tooltip_text = "带叉方块是箱子，空框是目标，小圆点是搬运员。"
	body.add_child(preview_card)
	var preview_body := VBoxContainer.new()
	preview_body.add_theme_constant_override("separation",4)
	preview_card.add_child(preview_body)
	_classic_preview_title = _label(preview_body,"",20,Color("efc98d"))
	_classic_preview_facts = _label(preview_body,"",14,Color("a8bfc4"))
	_classic_preview = LevelPreview.new()
	_classic_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_body.add_child(_classic_preview)
	_classic_preview_best = _label(preview_body,"",14,Color("83cdb8"))
	_classic_preview_best.custom_minimum_size.y = 22
	var preferred: Button
	for index: int in range(_classic_page*CLASSIC_PAGE_SIZE,mini((_classic_page+1)*CLASSIC_PAGE_SIZE,_store.entries.size())):
		var status: String = "已完成" if _store.is_completed(index) else "未完成"
		var best: String = _store.best_label(index)
		var text: String = "%03d\n%s" % [index+1,status]
		var button: Button = _button(_selection_grid,text,_open_level.bind(index))
		button.name = "ClassicLevel%03d" % (index+1)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 56
		button.add_theme_font_size_override("font_size",15)
		if _store.is_completed(index): button.add_theme_color_override("font_color",Color("83ddc2"))
		for state: String in ["normal","hover","pressed","disabled","focus"]:
			var style: StyleBox = button.get_theme_stylebox(state).duplicate()
			style.content_margin_top = 6
			style.content_margin_bottom = 6
			style.content_margin_left = 8
			style.content_margin_right = 8
			button.add_theme_stylebox_override(state,style)
		button.clip_text = true
		button.tooltip_text = text + ("\n"+best if not best.is_empty() else "")
		button.mouse_entered.connect(_preview_classic.bind(index))
		button.focus_entered.connect(_preview_classic.bind(index))
		if preferred == null or index == _classic_selected_index: preferred = button
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation",8)
	column.add_child(navigation)
	_button(navigation,"返回主菜单",_show_menu)
	_button(navigation,"上一页",_show_classic_select.bind(_classic_page-1),_classic_page==0)
	_label(navigation,"第 %d / %d 页" % [_classic_page+1,page_count],16).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(navigation,"下一页",_show_classic_select.bind(_classic_page+1),_classic_page==page_count-1)
	if presence.exists and presence.index >= 0 and presence.status != "invalid":
		_button(navigation,"继续经典关卡 · %03d" % (presence.index+1),_continue_game)
	_preview_classic(_classic_page*CLASSIC_PAGE_SIZE)
	_focus_later(preferred)

func _preview_classic(index: int) -> void:
	if not is_instance_valid(_classic_preview) or index < 0 or index >= _store.entries.size(): return
	var definition: Dictionary = _store.entries[index].definition
	_classic_preview.show_definition(definition)
	_classic_preview_title.text = "第 %03d 关" % (index+1)
	_classic_preview_facts.text = "%d只箱子 · %d个目标" % [definition.boxes.size(),definition.goals.size()]
	var best: String = _store.best_label(index)
	_classic_preview_best.text = best if not best.is_empty() else "点击关卡即可开始"

func _start_game() -> void:
	var index: int = _store.first_unfinished()
	if index < 0:
		_show_select()
		return
	if not _store.resume_presence().exists:
		_open_level(index)
		return
	# 开始新局会替换唯一继续槽，先让玩家明确选择，取消时不写入任何局面。
	var confirm := ConfirmationDialog.new()
	confirm.title = "重新开始挑战？"
	confirm.dialog_text = "将从“%s”的开头挑战，并替换当前继续记录。\n想保留当前局面，请取消并选择“继续上次作业”。" % _store.entries[index].title
	confirm.dialog_autowrap = true
	confirm.ok_button_text = "从头挑战"
	confirm.cancel_button_text = "保留进度"
	_screen.add_child(confirm)
	var menu_owner: WeakRef = weakref(_screen)
	confirm.confirmed.connect(func() -> void: _replace_resume.call_deferred(index,menu_owner))
	confirm.canceled.connect(confirm.queue_free)
	confirm.popup_centered(Vector2i(520,210))
	_focus_later(confirm.get_cancel_button())

func _replace_resume(index: int, menu_owner: WeakRef) -> void:
	# 原菜单已离开时，忽略旧弹窗延迟回调，不能把新页面强行切回游戏。
	if _page_name == "menu" and menu_owner.get_ref() == _screen: _open_level(index)

func _input(event: InputEvent) -> void:
	if is_instance_valid(_quit_dialog): return
	if _page_name != "restore" or not event is InputEventKey or not event.pressed: return
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if code == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_show_menu()

func _continue_game() -> void:
	if _page_name == "restore": return
	var column: VBoxContainer = _panel("正在恢复上次局面", "恢复完成后自动进入；取消不会修改存档。", "restore")
	var progress: Label = _label(column,"正在准备恢复…",18,Color("83cdb8"))
	var cancel: Button = _button(column,"取消并返回主菜单",_show_menu)
	_focus_later(cancel)
	_restore_job = _store.begin_restore()
	_advance_restore(_restore_job,weakref(_screen),progress)

func _advance_restore(job: RefCounted, owner: WeakRef, progress: Label) -> void:
	var last_update: int = 0
	while true:
		await get_tree().process_frame
		if not is_inside_tree() or _restore_job != job or owner.get_ref() != _screen: return
		if is_instance_valid(_quit_dialog): continue
		job.step(RESTORE_COMMAND_LIMIT,RESTORE_SLICE_USEC)
		var now: int = Time.get_ticks_msec()
		if now-last_update >= 100 or job.done:
			progress.text = "正在恢复 %d / %d 步" % [job.processed,job.total]
			last_update = now
		if job.done: break
	var result: Dictionary = job.result
	var current: bool = _store.is_restore_current(job)
	_restore_job = null
	if not result.ok or not current:
		_warning = str(result.get("error","恢复失败，原进度已保留。")) if not result.ok else "继续记录已变化，请重新选择继续。"
		_show_menu()
		return
	_open_level(result.index,result.session)

func _open_editor() -> void:
	if not _persist_active():
		return
	_clear_screen()
	_page_name = "editor"
	_editor = EditorPage.new()
	_editor.save_directory = save_directory.path_join("custom_levels")
	_editor.navigation_requested.connect(func(target: String) -> void:
		if target == "quit":
			# 原生草稿确认须先完成隐藏，再建立另一个独占弹窗。
			_request_quit.call_deferred()
		else: _show_menu())
	_screen.add_child(_editor)
	_editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _open_height_demo(demo_id: String = "height_demo") -> void:
	if not _persist_active():
		return
	if demo_id not in ["automatic_mechanisms_demo", "explicit_controls_demo", "contextual_climbing_demo", "power_resources_demo", "height_demo", "collapse_demo", "rocks_demo", "jets_demo", "spring_demo", "ice_demo", "portal_demo", "glue_demo", "group_surfaces_demo", "timed_glue_demo", "impact_demo", "water_demo", "fire_demo", "freeze_demo", "magnet_demo", "tagged_goals_demo", "weighted_boxes_demo", "chapter04_first_preview", "chapter04_second_preview", "chapter04_third_preview"]:
		return
	var loaded: Dictionary = GamePage.LevelLoader.load_file("res://data/demos/" + demo_id + ".json")
	if not loaded.ok:
		_show_error("体验关卡加载失败", "\n".join(PackedStringArray(loaded.errors)))
		return
	_clear_screen()
	_page_name = "height_demo"
	_game = GamePage.new()
	_game.level_definition = loaded.definition
	_game.campaign_mode = true
	_game.final_level = true
	_game.demo_mode = true
	if demo_id.begins_with("chapter04_"): _game.demo_title = "第四章 · 先行体验（不计主线进度）"
	_game.navigation_requested.connect(func(target: String) -> void:
		if target in ["menu", "finish"]: _show_menu()
		elif target == "select": _show_select())
	_screen.add_child(_game)
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _open_level(index: int, restored: RefCounted = null) -> void:
	if not _store.is_unlocked(index):
		_warning = "此关尚未解锁。"
		_show_select()
		return
	# 恢复页没有待保存局面；设置写入故障不能让已完成的恢复停在空进度页。
	var adopting_restore: bool = restored != null and _page_name == "restore" and _active_session == null
	if not adopting_restore and not _persist_active():
		return
	_clear_screen()
	_page_name = "game"
	_active_index = index
	if _classic_mode:
		_classic_page = index / CLASSIC_PAGE_SIZE
		_classic_selected_index = index
	else:
		_last_selected_index = index
	var entry: Dictionary = _store.entries[index]
	_active_session = restored as Session
	if _active_session == null:
		_active_session = Session.new()
		_active_session.configure(entry.definition)
	_game = GamePage.new()
	_game.level_definition = entry.definition
	_game.initial_session = _active_session
	_game.level_number = entry.chapter_number
	_game.chapter_title = entry.chapter_title
	_game.campaign_mode = true
	_game.final_level = _store.is_chapter_end(index)
	if _classic_mode: _game.final_action_label = "完成经典挑战"
	_game.session_updated.connect(_on_session_updated)
	_game.navigation_requested.connect(_on_navigation)
	_screen.add_child(_game)
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 恢复任务已证明此局面且尚无新操作；不要立刻同步重放并重写同一存档。
	# 新关仍保存初始槽，恢复后的操作自动保存与退出屏障保持原样。
	if restored == null: _persist_active()
	elif _store.has_pending(): _game.show_save_status(_warning)

func _on_session_updated(session: RefCounted) -> void:
	_active_session = session as Session
	if session.state.completed:
		_persist_active()
	else:
		_save_timer.start()

func _process(_delta: float) -> void:
	if _background_save == null: return
	var result: Dictionary = _background_save.poll()
	if result.changed: _show_persist_result(result)

func _exit_tree() -> void:
	if _restore_job != null:
		_restore_job.cancel()
		_restore_job = null
	if not _discard_on_exit: _flush_volume()
	if _background_save != null: _background_save.finish()

func _save_in_background() -> void:
	if _active_session == null or _active_index < 0: return
	if _active_session.state.completed:
		_persist_active()
		return
	var result: Dictionary = _background_save.submit(_active_index,_active_session)
	if not result.ok: _show_persist_result(result)

func _show_persist_result(result: Dictionary) -> void:
	_warning = "" if result.ok else result.get("error","写入失败")
	if result.ok and _store.has_pending():
		_warning = "仍有进度或设置未保存，请重试保存。"
	if is_instance_valid(_game): _game.show_save_status(_warning)
	_update_settings_status()

func _update_settings_status() -> void:
	if _page_name != "settings" or not is_instance_valid(_settings_status): return
	_settings_status.text = ("设置已保存 · %s %d × %d" % ["全屏" if get_window().mode==Window.MODE_FULLSCREEN else "窗口",get_window().size.x,get_window().size.y]) if _warning.is_empty() else "设置尚未保存：" + _warning
	_settings_status.tooltip_text = _settings_status.text
	_settings_status.add_theme_color_override("font_color",Color("93b9ac") if _warning.is_empty() else Color("efba62"))
	if is_instance_valid(_settings_retry): _settings_retry.visible = _store.has_pending()

func _persist_active() -> bool:
	_flush_volume()
	_save_timer.stop()
	if _background_save != null: _background_save.finish()
	# 经典进度隔离，但窗口设置仍属于全局；失败设置也须经过退出保存屏障。
	if _classic_mode and _main_store.has_pending():
		var preferences: Dictionary = _main_store.flush_pending()
		if not preferences.ok:
			_show_persist_result(preferences)
			return false
	var result: Dictionary
	if _active_session == null or _active_index < 0:
		result = _store.flush_pending()
	elif _active_session.state.completed:
		result = _store.record_complete(_active_index, _active_session)
	else:
		result = _store.save_session(_active_index, _active_session)
	if result.ok and _background_save != null: _background_save.acknowledge_sync_save()
	_show_persist_result(result)
	return result.ok

func _on_navigation(target: String) -> void:
	match target:
		"menu": _show_menu()
		"select": _show_select()
		"next":
			if _persist_active():
				_open_level(_active_index + 1)
		"finish":
			if _persist_active():
				_show_finished(_store.entries[_active_index].chapter_id)
		"retry_save": _persist_active()

func _show_finished(chapter_id: String) -> void:
	if _classic_mode:
		var classic_column: VBoxContainer = _panel("经典关卡挑战完成", "已完成第100关，还可以回到目录挑战其他关卡。", "finished")
		_label(classic_column,"已完成 %d / 100" % _completed_count(),24,Color("79dbc5"))
		_button(classic_column,"返回经典选关",_show_classic_select)
		_button(classic_column,"返回主菜单",_show_menu)
		return
	var indices: Array[int] = _store.chapter_indices(chapter_id)
	if indices.is_empty():
		_show_select()
		return
	var title: String = _store.entries[indices[0]].chapter_title
	var next_index: int = indices.back() + 1
	var column: VBoxContainer = _panel(title.get_slice(" · ", 0) + "完成", "本章作业完成，可重玩比较不同的运输方案。", "finished")
	_label(column, "已完成 %d / %d" % [_completed_count(chapter_id), indices.size()], 24, Color("79dbc5"))
	if next_index < _store.entries.size():
		_button(column, "进入下一章", _open_level.bind(next_index), not _store.is_unlocked(next_index))
	else:
		_label(column, "五章作业全部完成。可以返回选关，重玩不同的运输方案。", 18, Color("95a9b6"))
	_button(column, "重玩与查看成绩", _show_select)
	_button(column, "返回主菜单", _show_menu)

func _completed_count(chapter_id: String = "") -> int:
	var count: int = 0
	for index: int in range(_store.entries.size()):
		if (chapter_id.is_empty() or _store.entries[index].chapter_id == chapter_id) and _store.is_completed(index):
			count += 1
	return count

func _settings_card(parent: Node, title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.name=title
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	card.add_child(body)
	_label(body,title,21,Color("ecce95"))
	return body

func _volume_control(parent: Node, title: String, key: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label: Label = _label(row,title,17)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var value: Label = _label(row,str(roundi(float(_store.settings[key])*100))+"%",17,Color("a6c9c3"))
	value.autowrap_mode=TextServer.AUTOWRAP_OFF
	value.custom_minimum_size.x=64
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var slider := HSlider.new()
	slider.min_value=0
	slider.max_value=100
	slider.step=1
	slider.value=float(_store.settings[key])*100
	slider.custom_minimum_size=Vector2(280,24)
	parent.add_child(slider)
	slider.value_changed.connect(func(v: float) -> void:
		value.text=str(roundi(v))+"%"
		_pending_volume[key] = v / 100.0
		# 拖动立即试听，停下后合并写盘；页面离开和退出前强制提交最后值。
		if key == "master_volume": load("res://scripts/ui/action_feedback.gd").set_master(v / 100.0)
		else: load("res://scripts/ui/action_feedback.gd").set_effects(v / 100.0)
		_volume_timer.start())

func _flush_volume() -> void:
	if _pending_volume.is_empty() or _store == null: return
	_volume_timer.stop()
	if _background_save != null: _background_save.finish()
	var values: Dictionary = _pending_volume.duplicate()
	_pending_volume.clear()
	_show_persist_result(_store.save_settings(values))

func _show_settings(back: String) -> void:
	_settings_back=back
	var column: VBoxContainer = _panel("设置","让声音、画面和操作适合你。","settings")
	var grid := TabContainer.new()
	grid.custom_minimum_size.y=240
	column.add_child(grid)
	var sound: VBoxContainer = _settings_card(grid,"声音")
	_volume_control(sound,"总音量","master_volume")
	_volume_control(sound,"音效音量","sfx_volume")
	_label(sound,"音量调到0即可静音。",14,Color("93a6b1"))
	var display: VBoxContainer = _settings_card(grid,"画面")
	_label(display,"窗口模式",17)
	var mode := OptionButton.new()
	mode.add_item("窗口")
	mode.add_item("全屏")
	mode.select(1 if _store.settings.window_mode=="fullscreen" else 0)
	display.add_child(mode)
	mode.item_selected.connect(func(i: int) -> void: _save_setting("window_mode","fullscreen" if i==1 else "windowed"))
	_label(display,"窗口分辨率",17)
	var resolution := OptionButton.new()
	var sizes: Array[String] = ["auto","960x540","1280x720","1600x900","1920x1080"]
	for text: String in ["保持当前大小","960 × 540","1280 × 720","1600 × 900","1920 × 1080"]: resolution.add_item(text)
	resolution.select(sizes.find(str(_store.settings.window_size)))
	resolution.disabled=_store.settings.window_mode=="fullscreen"
	resolution.tooltip_text="尺寸会按当前屏幕和窗口边框适配；底部显示实际窗口大小。"
	display.add_child(resolution)
	resolution.item_selected.connect(func(i: int) -> void: _save_setting("window_size",sizes[i]))
	mode.item_selected.connect(func(i: int) -> void: resolution.disabled=i==1)
	var play: VBoxContainer = _settings_card(grid,"游玩偏好")
	var select := CheckButton.new()
	select.text="自由选择关卡"
	select.button_pressed=_store.settings.free_select
	play.add_child(select)
	select.toggled.connect(func(v: bool) -> void: _save_setting("free_select",v))
	_label(play,"开启后可直接体验任意关卡，成绩照常记录。",14,Color("93a6b1"))
	var motion := CheckButton.new()
	motion.text="减少菜单动态"
	motion.button_pressed=_store.settings.reduce_motion
	play.add_child(motion)
	motion.toggled.connect(func(v: bool) -> void: _save_setting("reduce_motion",v))
	var controls: VBoxContainer = _settings_card(grid,"操作速查")
	_label(controls,"方向键 / WASD   移动与推箱
Z 撤销    X 回退推动    R 重开
H 提示    Esc 暂停 / 返回
E 爆破（仅标记位置）
[ / ] 转向    V 俯视    C 复位",15,Color("b5c9ce"))
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation",12)
	column.add_child(status_row)
	_settings_status = _label(status_row,"更改后自动保存 · 当前画面 %d × %d" % [get_window().size.x,get_window().size.y],14,Color("93b9ac"))
	_settings_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_status.max_lines_visible = 2
	_settings_status.custom_minimum_size.y = 24
	_settings_retry = _button(status_row,"重试保存设置",func() -> void:
		if _background_save!=null: _background_save.finish()
		_show_persist_result(_store.flush_pending()))
	_settings_retry.visible = _store.has_pending()
	if not _warning.is_empty(): _update_settings_status()
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation",16)
	column.add_child(actions)
	var reset: Button = _button(actions,"恢复默认设置",func() -> void:
		_flush_volume()
		var result: Dictionary = _store.save_settings({"master_volume":1.0,"sfx_volume":1.0,"window_mode":"windowed","window_size":"auto","free_select":false,"reduce_motion":false})
		_show_persist_result(result)
		_apply_preferences()
		_show_settings("menu"))
	reset.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var back_button: Button = _button(actions,"返回主菜单",_show_menu)
	back_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var sliders: Array[Node] = grid.find_children("*","HSlider",true,false)
	if not sliders.is_empty(): _focus_later(sliders[0])

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(_quit_dialog): return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_ESCAPE and _page_name in ["settings","select","classic_select"]:
		_show_menu()
		get_viewport().set_input_as_handled()

func _save_setting(key: String, value: Variant) -> void:
	_flush_volume()
	if _background_save != null: _background_save.finish()
	var values: Dictionary = {key: value}
	var result: Dictionary = _main_store.save_settings(values)
	_store.settings = _main_store.settings
	_warning = "" if result.ok else result.get("error", "设置未保存")
	_apply_preferences(key in ["window_mode","window_size"])
	_update_settings_status()

func _toggle_window() -> void:
	var mode: String = "windowed" if _store.settings.get("window_mode", "windowed") == "fullscreen" else "fullscreen"
	_save_setting("window_mode", mode)

func _apply_preferences(apply_window: bool = true) -> void:
	load("res://scripts/ui/action_feedback.gd").set_master(float(_store.settings.get("master_volume", 1.0)))
	load("res://scripts/ui/action_feedback.gd").set_effects(float(_store.settings.get("sfx_volume",1.0)))
	if not apply_window or DisplayServer.get_name() == "headless":
		return
	var fullscreen: bool = _store.settings.get("window_mode", "windowed") == "fullscreen"
	var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode: DisplayServer.window_set_mode(mode)
	if not fullscreen and _store.settings.get("window_size","auto")!="auto":
		var parts: PackedStringArray = str(_store.settings.window_size).split("x")
		var wanted := Vector2i(int(parts[0]),int(parts[1]))
		_fit_windowed_size(wanted)

func _fit_windowed_size(wanted: Vector2i) -> void:
	var id: int = get_window().get_window_id()
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen(id))
	var client_position: Vector2i = DisplayServer.window_get_position(id)
	var frame_position: Vector2i = DisplayServer.window_get_position_with_decorations(id)
	var inset: Vector2i = client_position-frame_position
	var border: Vector2i = (DisplayServer.window_get_size_with_decorations(id)-DisplayServer.window_get_size(id)).max(Vector2i.ZERO)
	var target: Vector2i = wanted.min((usable.size-border).max(Vector2i.ONE)).max(get_window().min_size)
	var last_position: Vector2i = (usable.end-target-border).max(usable.position)
	var fitted := Vector2i(clampi(frame_position.x,usable.position.x,last_position.x),clampi(frame_position.y,usable.position.y,last_position.y))
	get_window().size=target
	get_window().position=fitted+inset

func _show_error(title: String, message: String) -> void:
	var column: VBoxContainer = _panel(title, message, "error")
	_button(column, "退出游戏", func() -> void: get_tree().quit())

func _on_close_requested() -> void:
	if is_instance_valid(_quit_dialog):
		_quit_dialog.grab_focus()
		return
	if is_instance_valid(_editor):
		_editor.request_exit("quit")
		return
	_request_quit()

func _request_quit() -> void:
	if is_instance_valid(_quit_dialog): return
	if _persist_active():
		get_tree().quit()
		return
	# 写入失败时保持当前局面；只有玩家明确放弃未保存更改才退出。
	var owner: Control = _screen
	var previous_mode: ProcessMode = owner.process_mode
	owner.process_mode = Node.PROCESS_MODE_DISABLED
	var dialog := ConfirmationDialog.new()
	_quit_dialog = dialog
	dialog.title = "还有更改未保存"
	dialog.dialog_text = "保存未成功。已有存档会保留，本次未保存的进度或设置可能丢失。\n可以留在游戏中处理后重试退出。\n\n" + _warning
	dialog.dialog_autowrap = true
	dialog.ok_button_text = "不保存并退出"
	dialog.cancel_button_text = "留在游戏"
	add_child(dialog)
	dialog.canceled.connect(func() -> void:
		if _quit_dialog != dialog: return
		_quit_dialog = null
		if is_instance_valid(owner) and owner == _screen: owner.process_mode = previous_mode
		dialog.queue_free())
	dialog.confirmed.connect(func() -> void:
		if _quit_dialog != dialog or not is_instance_valid(owner) or owner != _screen: return
		_discard_on_exit = true
		get_tree().quit())
	dialog.popup_centered(Vector2i(560,260))
	_focus_later(dialog.get_cancel_button())
