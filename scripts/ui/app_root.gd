extends Control
## 单机流程入口，页面不直接操作文件。

const UiStyle = preload("res://scripts/ui/ui_style.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
const BackgroundSave = preload("res://scripts/services/background_session_save.gd")
const Session = preload("res://scripts/game/game_session.gd")
const GamePage = preload("res://scripts/ui/game_page.gd")
const EditorPage = preload("res://scripts/editor/editor_page.gd")

@export var developer_tools: bool = false
@export var save_directory: String = "user://"
@export var catalog_path: String = "res://data/levels/catalog.json"
var _store: Store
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
var _save_timer: Timer

func _ready() -> void:
	_apply_ui_scale()
	get_window().size_changed.connect(_apply_ui_scale)
	_build_theme()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.timeout.connect(_save_in_background)
	add_child(_save_timer)
	_store = Store.new(save_directory, catalog_path)
	var result: Dictionary = _store.load_all()
	_background_save = BackgroundSave.new(_store)
	_ready_ok = result.ok
	if not _ready_ok:
		_show_error("无法加载关卡目录", "\n".join(PackedStringArray(result.get("errors", []))))
		return
	_warning = _store.last_warning
	_apply_preferences()
	get_window().close_requested.connect(_on_close_requested)
	get_tree().auto_accept_quit = false
	_show_menu()

func _apply_ui_scale() -> void:
	# 小窗口使用真实逻辑空间，避免1280画布在960窗口把文字缩至75%。
	# 大窗口同比放大界面；只影响显示，不进入关卡状态或成绩身份。
	var physical: Vector2i = get_window().size
	var scale: float = maxf(1.0,minf(float(physical.x)/1280.0,float(physical.y)/720.0))
	var logical := Vector2i(roundi(physical.x/scale),roundi(physical.y/scale))
	if get_window().content_scale_size != logical: get_window().content_scale_size = logical

func _build_theme() -> void:
	theme = UiStyle.create_theme()
	var background := ColorRect.new()
	background.color = Color("111d26")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _clear_screen() -> void:
	if is_instance_valid(_screen):
		_screen.set_process_input(false)
		remove_child(_screen)
		_screen.queue_free()
	_game = null
	_editor = null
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
		margin.add_theme_constant_override("margin_" + side, 32)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 14)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	column.custom_minimum_size.x = 640
	column.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(column)
	_label(column, "库洛推箱子  /  离线单机", 18, Color("efba62"))
	_label(column, title, 32)
	_label(column, subtitle, 20)
	if not _warning.is_empty():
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

func _button(parent: Node, text: String, callback: Callable, disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	if text == "开始挑战":
		button.theme_type_variation = "PrimaryButton"
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _show_menu() -> void:
	if not _persist_active():
		return
	var column: VBoxContainer = _panel("整理有序，步步为营", "先观察，再推动。错误可以撤销，进度保存在本机。", "menu")
	_button(column, "继续上次作业", _continue_game, not _store.has_resume())
	_button(column, "开始挑战", _start_game)
	_button(column, "选择关卡", _show_select)
	_button(column, "关卡编辑器", _open_editor)
	if developer_tools: _build_development_menu(column)
	_button(column, "设置", func() -> void: _show_settings("menu"))
	_button(column, "退出游戏", _on_close_requested)
	var shown: Dictionary = {}
	for entry: Dictionary in _store.entries:
		if not shown.has(entry.chapter_id):
			shown[entry.chapter_id] = true
			_label(column, "%s · 已完成 %d / %d" % [entry.chapter_title, _completed_count(entry.chapter_id), _store.chapter_indices(entry.chapter_id).size()], 18, Color("95a9b6"))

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
	if not _persist_active():
		return
	var column: VBoxContainer = _panel("选择关卡", "按顺序解锁；也可在设置中开启自由选关。", "select")
	var chapter: String = ""
	for index: int in range(_store.entries.size()):
		var entry: Dictionary = _store.entries[index]
		if entry.chapter_id != chapter:
			chapter = entry.chapter_id
			_label(column, entry.chapter_title, 24, Color("efba62"))
		var unlocked: bool = _store.is_unlocked(index)
		var status: String = "已完成" if _store.is_completed(index) else ("可挑战" if unlocked else "先完成上一关")
		var text: String = "%02d  %s  ·  %s  %s" % [index + 1, entry.title, status, _store.best_label(index)]
		_button(column, text, _open_level.bind(index), not unlocked)
	_button(column, "选关设置", func() -> void: _show_settings("select"))
	_button(column, "返回主菜单", _show_menu)

func _start_game() -> void:
	var index: int = _store.first_unfinished()
	if index < 0:
		_show_select()
	else:
		_open_level(index)

func _continue_game() -> void:
	var result: Dictionary = _store.restore_session()
	if not result.ok:
		_warning = result.get("error", "恢复失败，可从选关重新开始。")
		_show_menu()
		return
	_open_level(result.index, result.session)

func _open_editor() -> void:
	if not _persist_active():
		return
	_clear_screen()
	_page_name = "editor"
	_editor = EditorPage.new()
	_editor.save_directory = save_directory.path_join("custom_levels")
	_editor.navigation_requested.connect(func(target: String) -> void:
		if target == "quit":
			if _persist_active(): get_tree().quit()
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
	if not _persist_active():
		return
	_clear_screen()
	_page_name = "game"
	_active_index = index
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
	_game.session_updated.connect(_on_session_updated)
	_game.navigation_requested.connect(_on_navigation)
	_screen.add_child(_game)
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_persist_active()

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

func _persist_active() -> bool:
	_save_timer.stop()
	if _background_save != null: _background_save.finish()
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

func _show_settings(back: String) -> void:
	_settings_back = back
	var column: VBoxContainer = _panel("设置", "本机保存；辅助选关不会伪造通关记录。", "settings")
	var free_select := CheckButton.new()
	free_select.text = "自由选关"
	free_select.button_pressed = _store.settings.get("free_select", false)
	free_select.toggled.connect(func(value: bool) -> void: _save_setting("free_select", value))
	column.add_child(free_select)
	_button(column, "切换全屏 / 窗口", _toggle_window)
	if _store.has_pending():
		_button(column, "重试保存设置", func() -> void:
			if _background_save != null: _background_save.finish()
			var result: Dictionary = _store.flush_pending()
			_warning = "" if result.ok else result.error
			_show_settings(_settings_back))
	_label(column, "主音量（0为静音）", 18, Color("95a9b6"))
	var volume := SpinBox.new()
	volume.min_value = 0
	volume.max_value = 100
	volume.step = 5
	volume.suffix = "%"
	volume.value = float(_store.settings.get("master_volume", 1.0)) * 100.0
	volume.value_changed.connect(func(value: float) -> void: _save_setting("master_volume", value / 100.0))
	column.add_child(volume)
	_label(column, "当前为基础动作音效；位移动画与音乐仍在后续制作。", 18, Color("95a9b6"))
	_button(column, "返回", func() -> void:
		if _settings_back == "select": _show_select()
		else: _show_menu())

func _save_setting(key: String, value: Variant) -> void:
	if _background_save != null: _background_save.finish()
	var values: Dictionary = {key: value}
	var result: Dictionary = _store.save_settings(values)
	_warning = "" if result.ok else result.get("error", "设置未保存")
	_apply_preferences()
	if not result.ok:
		_show_settings(_settings_back)

func _toggle_window() -> void:
	var mode: String = "windowed" if _store.settings.get("window_mode", "windowed") == "fullscreen" else "fullscreen"
	_save_setting("window_mode", mode)

func _apply_preferences() -> void:
	load("res://scripts/ui/action_feedback.gd").set_master(float(_store.settings.get("master_volume", 1.0)))
	if DisplayServer.get_name() == "headless":
		return
	var fullscreen: bool = _store.settings.get("window_mode", "windowed") == "fullscreen"
	var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode: DisplayServer.window_set_mode(mode)

func _show_error(title: String, message: String) -> void:
	var column: VBoxContainer = _panel(title, message, "error")
	_button(column, "退出游戏", func() -> void: get_tree().quit())

func _on_close_requested() -> void:
	if is_instance_valid(_editor):
		_editor.request_exit("quit")
		return
	if not _persist_active():
		if not is_instance_valid(_game):
			_show_settings("menu")
		return
	get_tree().quit()
