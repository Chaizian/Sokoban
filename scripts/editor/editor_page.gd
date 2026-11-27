extends Control
## 编辑草稿与试玩会话分离；文件操作只走JSON仓库。
signal navigation_requested(target: String)
const ProofPanel = preload("res://scripts/editor/witness_panel.gd")
const Replay = preload("res://scripts/editor/witness_replay.gd")
const BuildCanvas = preload("res://scripts/editor/build_canvas.gd")
const Document = preload("res://scripts/editor/editor_document.gd")
const Repository = preload("res://scripts/editor/editor_repository.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Board = preload("res://scripts/ui/board_view_3d.gd")
const Game = preload("res://scripts/ui/game_page.gd")
const Style = preload("res://scripts/ui/ui_style.gd")
const Solver = preload("res://scripts/editor/level_solver.gd")
const TOOLS: Array[String] = ["air", "stone", "wall", "breakable", "actor", "box", "goal", "rock", "jet", "spring", "ice", "portal", "glue", "lava", "water_box", "frost", "fire_box", "pond", "ice_box", "metal_box", "magnet_attract", "magnet_repel", "heavy_box", "strong_actor"]
const NAMES: Array[String] = ["擦除", "地板石块", "墙", "可破坏支撑", "角色", "货箱", "目标", "落石", "喷口", "弹簧墙", "冰面", "传送格", "粘胶", "岩浆", "水箱", "冰障", "火箱", "水格", "冰箱", "金属箱", "吸引磁体", "排斥磁体", "重箱", "强力角色"]
var save_directory: String = "user://custom_levels"
var document: Document
var repository: RefCounted
var _impact_enabled: CheckButton
var _proof_panel: Control
var _replay_view: Control
var _workspace: VBoxContainer
var _palette_buttons: Array[Button] = []
var _coordinate: Label
var _grid: Control
var _view: Control
var _status: Label
var _title: LineEdit
var _layer: SpinBox
var _width: SpinBox
var _depth: SpinBox
var _tag: OptionButton
var _tag_fields: HBoxContainer
var _tool: OptionButton
var _glue_turns: SpinBox
var _glue_mode: OptionButton
var _glue_fields: HBoxContainer
var _portal_pair: LineEdit
var _portal_fields: HBoxContainer
var _spring_fields: HBoxContainer
var _spring_range: SpinBox
var _spring_capacity: SpinBox
var _direction: OptionButton
var _list: ItemList
var _entries: Array = []
var _confirm: ConfirmationDialog
var _pending: Callable
var _import_dialog: FileDialog
var _export_dialog: FileDialog
var _game: Control
var _scroll: ScrollContainer
var _zoom: HSlider
var _solver: RefCounted
var _solving: bool = false
var _solve_status: Label
var _solve_timer: Timer
var _pending_exit: String = ""
var _search_definition: Dictionary = {}
var _checked_definition: Dictionary = {}
var _score_error: String = ""

func _ready() -> void:
	theme = Style.create_theme()
	document = Document.new()
	document.new_level()
	repository = Repository.new(save_directory)
	_build()
	_refresh()
	_refresh_list()

func _button(parent: Node, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _label(parent: Node, label: String) -> Label:
	var node := Label.new()
	node.text = label
	parent.add_child(node)
	return node

func _spin(parent: Node, minimum: int, maximum: int, value: int) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.value = value
	parent.add_child(spin)
	return spin

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color("111d26")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll = ScrollContainer.new()
	add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.offset_top = 18
	_scroll.offset_left = 18
	_scroll.offset_right = -18
	_scroll.offset_bottom = -18
	_workspace = VBoxContainer.new()
	_workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workspace.add_theme_constant_override("separation", 6)
	_scroll.add_child(_workspace)
	_label(_workspace, "体素关卡编辑器 · 按高度层绘制，右侧查看立体关系")
	var row := _row(_workspace)
	_title = LineEdit.new()
	_title.custom_minimum_size.x = 250
	row.add_child(_title)
	_button(row, "应用名称", _rename)
	_label(row, "新建尺寸")
	_width = _spin(row, 4, 24, 9)
	_depth = _spin(row, 4, 24, 7)
	_button(row, "新建", func() -> void: _discard_then(_new))
	_button(row, "返回主菜单", func() -> void: request_exit("menu"))
	var file_row: HBoxContainer = row
	row = _row(_workspace)
	_button(row, "撤销", func() -> void: document.undo(); _refresh())
	_button(row, "重做", func() -> void: document.redo(); _refresh())
	_button(row, "结构校验", _validate)
	_button(row, "保存草稿", _save_draft)
	_button(row, "恢复草稿", func() -> void: _discard_then(_restore_draft))
	_button(row, "保存可玩关卡", _save_level)
	_button(row, "另存副本", func() -> void:
		document.make_copy()
		_refresh()
		_save_level())
	_button(row, "试玩", _play_draft)
	_button(row, "检查可解性", _solve)
	_button(row, "取消求解", func() -> void:
		if _solving: _solver.cancel())
	var advanced := VBoxContainer.new()
	var advanced_toggle := _button(file_row, "文件 / 高级 ▸", func() -> void: advanced.visible = not advanced.visible)
	advanced_toggle.tooltip_text = "导入与导出关卡文件"
	_workspace.add_child(advanced)
	advanced.hide()
	_impact_enabled = CheckButton.new()
	_impact_enabled.text = "撞击破坏可破坏体素"
	_impact_enabled.tooltip_text = "弹射或至少下落1格的箱子、落石可撞碎标记方块；普通行走或推箱接触不破坏。"
	advanced.add_child(_impact_enabled)
	_impact_enabled.toggled.connect(func(enabled: bool) -> void:
		_grid.finish_stroke()
		document.set_impact_enabled(enabled)
		_refresh())
	_proof_panel = ProofPanel.new()
	_proof_panel.definition_provider = func() -> Dictionary: return document.export_definition()
	_proof_panel.replay_requested.connect(_open_replay)
	advanced.add_child(_proof_panel)
	row = _row(advanced)
	_button(row, "导入JSON", func() -> void: _discard_then(func() -> void: _import_dialog.popup_centered(Vector2i(800, 500))))
	_button(row, "导出JSON", func() -> void:
		if document.validate().ok: _export_dialog.popup_centered(Vector2i(800, 500))
		else: _status.text = "导出前必须通过结构校验，未完成布局请保存草稿。")
	row = _row(_workspace)
	_label(row, "绘制高度层")
	_layer = _spin(row, -1, 4, 0)
	_layer.value_changed.connect(func(_value: float) -> void: _refresh())
	_tool = OptionButton.new()
	for name: String in NAMES: _tool.add_item(name)
	row.add_child(_tool)
	_tool.hide()
	_tool.item_selected.connect(func(_index: int) -> void: _sync_palette())
	_direction = OptionButton.new()
	for name: String in ["右 R", "下 D", "左 L", "上 U"]: _direction.add_item(name)
	row.add_child(_direction)
	_label(row, "网格缩放")
	_zoom = HSlider.new()
	_zoom.min_value = 24
	_zoom.max_value = 48
	_zoom.step = 4
	_zoom.value = 32
	_zoom.custom_minimum_size.x = 100
	_zoom.value_changed.connect(func(_value: float) -> void: _refresh())
	row.add_child(_zoom)
	_tag_fields = _row(row)
	_label(_tag_fields, "图形标签")
	_tag = OptionButton.new()
	for label: String in ["中性", "○圆", "△三角", "□方形"]: _tag.add_item(label)
	_tag.tooltip_text = "只影响箱子与目标；元素、材质独立，图形相同才能归位。"
	_tag_fields.add_child(_tag)
	_tag.item_selected.connect(func(_index: int) -> void: _grid.finish_stroke())
	_spring_fields = _row(row)
	var spring_row: HBoxContainer = _spring_fields
	_label(spring_row, "弹簧射程")
	_spring_range = _spin(spring_row, 1, 12, 3)
	_label(spring_row, "承载")
	_spring_capacity = _spin(spring_row, 1, 12, 1)
	_label(spring_row, "方向共用上方选择 · 自动锚在墙/石块")
	_portal_fields = _row(row)
	_label(_portal_fields, "配对ID")
	_portal_pair = LineEdit.new()
	_portal_pair.text = "pair_a"
	_portal_pair.max_length = 64
	_portal_pair.custom_minimum_size.x = 150
	_portal_fields.add_child(_portal_pair)
	_label(_portal_fields, "每组恰2个端点才能导出；单端点可保存草稿")
	_glue_fields = _row(row)
	_label(_glue_fields, "胶模式")
	_glue_mode = OptionButton.new()
	_glue_mode.add_item("组合胶台")
	_glue_mode.add_item("固定粘胶墙")
	_glue_fields.add_child(_glue_mode)
	_label(_glue_fields, "回合")
	_glue_turns = _spin(_glue_fields, 0, 9, 0)
	_glue_turns.tooltip_text = "0为持续胶；有效行动后递减，粘合当回合不扣。"
	_label(_glue_fields, "0为持续胶")
	_build_palette()
	_coordinate = _label(_workspace, "左键拖动布置 · 右键擦除 · 每笔可整体撤销")
	var body := _row(_workspace)
	var grid_scroll := ScrollContainer.new()
	grid_scroll.custom_minimum_size = Vector2(440, 320)
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(grid_scroll)
	_grid = BuildCanvas.new()
	grid_scroll.add_child(_grid)
	_grid.stroke_started.connect(document.begin_stroke)
	_grid.stroke_ended.connect(document.end_stroke)
	_grid.painted.connect(_place)
	_grid.hovered.connect(func(cell: Vector3i) -> void: _coordinate.text = "x=%d  y=%d  高度=%d · 左键布置 / 右键擦除" % [cell.x, cell.y, cell.z])
	_view = Board.new()
	_view.custom_minimum_size = Vector2(480, 320)
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_view)
	_status = _label(_workspace, "草稿可暂时不合法；结构校验不代表已证明可解。")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 900
	_solve_status = _label(_workspace, "可解性：尚未检查。预算3000局面/2秒，超限为未知。")
	_solve_timer = Timer.new()
	_solve_timer.wait_time = 0.1
	_solve_timer.timeout.connect(func() -> void:
		if _solving: _solve_status.text = "正在搜索：已展开%d局面，可取消。" % _solver.explored)
	add_child(_solve_timer)
	_label(_workspace, "圆环目标可与货箱/角色共格；角色笔刷移动唯一角色。")
	_label(_workspace, "绘制层只显示该高度；立体预览只读。试玩后返回原草稿，含工具、高度层和视图。")
	_label(_workspace, "本机自定义关卡（与内置章节进度隔离）")
	_list = ItemList.new()
	_list.custom_minimum_size.y = 140
	_list.auto_height = false
	_workspace.add_child(_list)
	row = _row(_workspace)
	_button(row, "刷新列表", _refresh_list)
	_button(row, "编辑选中关卡", func() -> void:
		var data: Dictionary = _selected()
		if not data.is_empty(): _discard_then(func() -> void: _load_level(data)))
	_button(row, "游玩选中关卡", func() -> void:
		var data: Dictionary = _selected()
		if not data.is_empty(): _play(data))
	_button(row, "删除选中关卡", _delete_selected)
	_confirm = ConfirmationDialog.new()
	add_child(_confirm)
	_confirm.confirmed.connect(func() -> void:
		var callback: Callable = _pending
		_pending = Callable()
		if callback.is_valid(): callback.call())
	_import_dialog = FileDialog.new()
	_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.filters = PackedStringArray(["*.json ; JSON关卡"])
	_import_dialog.file_selected.connect(_import_path)
	add_child(_import_dialog)
	_export_dialog = FileDialog.new()
	_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.filters = PackedStringArray(["*.json ; JSON关卡"])
	_export_dialog.current_file = "custom_level.json"
	_export_dialog.file_selected.connect(_export_path)
	add_child(_export_dialog)

func _refresh() -> void:
	var data: Dictionary = document.export_definition()
	if _solving and data != _search_definition:
		_solver.cancel()
	elif not _solving and not _checked_definition.is_empty() and data != _checked_definition:
		_checked_definition = {}
		_solve_status.text = "可解性：草稿已改变，需要重新检查。"
	_impact_enabled.set_pressed_no_signal(data.required_features.has("impact_breaking"))
	_title.text = data.title
	var bounds: Dictionary = data.maps[0].bounds
	_layer.set_block_signals(true)
	_layer.min_value = int(bounds.min_h)
	_layer.max_value = int(bounds.min_h) + int(bounds.height) - 1
	_layer.value = clampf(_layer.value, _layer.min_value, _layer.max_value)
	_layer.set_block_signals(false)
	_proof_panel.refresh()
	_grid.display(data, int(_layer.value), _zoom.value)
	_view.display(data, Rules.build_initial_state(data))

func _build_palette() -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 106
	_workspace.add_child(scroll)
	var row := _row(scroll)
	_palette_buttons.resize(TOOLS.size())
	for category: String in ["地形", "物体", "机关"]:
		var column := VBoxContainer.new()
		row.add_child(column)
		_label(column, category)
		var cards := GridContainer.new()
		cards.columns = 3
		column.add_child(cards)
		var indices: Array = {"地形": [0, 1, 2, 3, 13, 15, 17], "物体": [4, 5, 6, 14, 16, 18, 19, 22, 23], "机关": [7, 8, 9, 10, 11, 12, 20, 21]}[category]
		for index: int in indices:
			var button := Button.new()
			button.text = "\n" + NAMES[index]
			button.toggle_mode = true
			button.custom_minimum_size = Vector2(68, 60)
			button.add_theme_font_size_override("font_size", 14)
			button.alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.tooltip_text = NAMES[index] + "：拖动连续布置"
			cards.add_child(button)
			button.draw.connect(func() -> void: BuildCanvas.draw_tool(button, Rect2((button.size.x - 28) * 0.5, 4, 28, 28), TOOLS[index]))
			button.pressed.connect(func() -> void:
				_grid.finish_stroke()
				_tool.select(index)
				_sync_palette())
			_palette_buttons[index] = button
			if TOOLS[index] == "lava": button.tooltip_text = "实心承重岩浆；站在其上危险，六面接触水箱后冷却成石块。"
			if TOOLS[index] == "water_box": button.tooltip_text = "水元素箱：六面接触冷却岩浆，不消耗水箱。"
	_sync_palette()

func _sync_palette() -> void:
	_tag.disabled = TOOLS[_tool.selected] not in ["box", "goal", "water_box", "fire_box", "ice_box", "metal_box", "heavy_box"]
	_tag_fields.visible = not _tag.disabled
	_portal_fields.visible = TOOLS[_tool.selected] == "portal"
	_glue_fields.visible = TOOLS[_tool.selected] == "glue"
	_spring_fields.visible = TOOLS[_tool.selected] == "spring"
	for index: int in range(_palette_buttons.size()):
		_palette_buttons[index].set_pressed_no_signal(index == _tool.selected)

func _place(cell: Vector3i, erase: bool) -> void:
	var result: Dictionary = document.place(cell, "air" if erase else TOOLS[_tool.selected], ["R", "D", "L", "U"][_direction.selected], int(_spring_range.value), int(_spring_capacity.value), _portal_pair.text, ["bond", "anchor"][_glue_mode.selected], int(_glue_turns.value), Document.TAGS[_tag.selected])
	_status.text = "已布置；整笔可撤销。" if result.ok else "；".join(PackedStringArray(result.errors))
	if result.ok and not erase and TOOLS[_tool.selected] == "portal": _status.text += " 传送格：每个配对ID恰2个端点才可导出，当前可保存草稿。"
	_refresh()

# 旧测试读取符号的兼容接口；实际画布不使用字符。
func _symbol(data: Dictionary, position: Vector3i) -> String:
	var coordinate: Array = [position.x, position.y, position.z]
	var symbol: String = "·"
	for voxel: Dictionary in data.maps[0].voxels:
		if voxel.position == coordinate: symbol = {"stone": "▧", "wall": "#", "breakable": "!", "lava": "≈"}.get(voxel.kind, "?")
	for group: String in ["goals", "rocks", "boxes", "actors", "hazards"]:
		for entity: Dictionary in data.get(group, []):
			if entity.position == coordinate: symbol = {"goals": "◇", "rocks": "R", "boxes": "$", "actors": "@", "hazards": ">"}[group]
	return symbol

func _paint(position: Vector3i) -> void:
	var result: Dictionary = document.paint(position, TOOLS[_tool.selected], ["R", "D", "L", "U"][_direction.selected], int(_spring_range.value), int(_spring_capacity.value), _portal_pair.text, ["bond", "anchor"][_glue_mode.selected], int(_glue_turns.value), Document.TAGS[_tag.selected])
	_status.text = "已绘制；草稿尚未保存。" if result.ok else str(result.get("error", "无法绘制。"))
	_refresh()

func _rename() -> void:
	var result: Dictionary = document.set_title(_title.text)
	_status.text = "名称已更新。" if result.ok else str(result.get("error", "名称无效。"))
	_refresh()

func _new() -> void:
	document.new_level(int(_width.value), int(_depth.value))
	_layer.value = 0
	_refresh()
	_status.text = "已新建草稿。"

func _discard_then(callback: Callable) -> void:
	if not document.is_dirty() and _score_error.is_empty(): callback.call(); return
	_pending = callback
	_confirm.dialog_text = "当前草稿或自定义成绩尚未保存，确认放弃并继续？"
	_confirm.popup_centered()

func request_exit(target: String) -> void:
	if _solving:
		_pending_exit = target
		_solver.cancel()
		return
	_discard_then(func() -> void: navigation_requested.emit(target))

func _validate() -> void:
	var result: Dictionary = document.validate()
	_status.text = "结构校验通过；未进行自动求解，仍需试玩。" if result.ok else "\n".join(PackedStringArray(result.errors))

func _save_draft() -> void:
	var result: Dictionary = repository.save_draft(document.export_definition())
	if result.ok: document.mark_saved()
	_status.text = "草稿已保存，可继续编辑。" if result.ok else result.error

func _restore_draft() -> void:
	var result: Dictionary = repository.load_draft()
	var recovered: bool = bool(result.get("recovered", false))
	if result.ok: result = document.load_draft(result.definition)
	_status.text = ("主草稿不可用，已从有效备份恢复。" if recovered else "草稿已恢复。") if result.ok else str(result.get("error", "无法恢复草稿。"))
	_refresh()

func _save_level() -> void:
	var data: Dictionary = _proof_panel.attach(document.export_definition())
	var checked: Dictionary = document.validate()
	if not checked.ok:
		_status.text = "保存前需要修复结构错误：" + "\n".join(PackedStringArray(checked.errors))
		return
	var path: String = repository.directory.path_join("levels").path_join(data.id + ".json")
	if FileAccess.file_exists(path):
		var old: Dictionary = Loader.load_file(path)
		if not old.ok or Rules.Codec.canonical(old.definition) != Rules.Codec.canonical(data):
			_pending = func() -> void: _save_level_data(data)
			_confirm.dialog_text = "同ID关卡已存在。确认覆盖其布局？取消后可使用“另存副本”保留两份。"
			_confirm.popup_centered()
			return
	_save_level_data(data)

func _save_level_data(data: Dictionary) -> void:
	var result: Dictionary = repository.save_level(data)
	if result.ok and _same_draft(data): document.mark_saved()
	_status.text = "已保存到本机自定义列表。" if result.ok else result.error
	_refresh_list()

func _refresh_list() -> void:
	var result: Dictionary = repository.list_levels()
	_entries = result.entries
	_list.clear()
	for data: Dictionary in _entries:
		var best: String = repository.best_label(data)
		_list.add_item(data.title + "  " + ("可解性未知" if best.is_empty() else "已通关 · " + best))
	if not result.ok: _status.text = "\n".join(PackedStringArray(result.errors))

func _selected() -> Dictionary:
	var selected: PackedInt32Array = _list.get_selected_items()
	if selected.is_empty(): _status.text = "请先选择一关。"; return {}
	return _entries[selected[0]].duplicate(true)

func _load_level(data: Dictionary) -> void:
	var result: Dictionary = document.load_definition(data)
	_status.text = "关卡已载入编辑。" if result.ok else str(result.get("error", "导入失败。"))
	_refresh()

func _delete_selected() -> void:
	var data: Dictionary = _selected()
	if data.is_empty(): return
	_pending = func() -> void:
		var result: Dictionary = repository.delete_level(data.id)
		_status.text = "关卡已移入本机回收目录，当前草稿不受影响。" if result.ok else result.error
		_refresh_list()
	_confirm.dialog_text = "确认从自定义列表删除“%s”？当前草稿不会改变，原JSON移入本机回收目录。" % data.title
	_confirm.popup_centered()

func _import_path(path: String) -> void:
	var result: Dictionary = Loader.load_file(path)
	if result.ok: _load_level(result.definition)
	else: _status.text = "\n".join(PackedStringArray(result.errors))

func _export_path(path: String) -> void:
	var result: Dictionary = repository.export_level(path, _proof_panel.attach(document.export_definition()))
	_status.text = "JSON已导出。" if result.ok else result.error

func _play_draft() -> void:
	var result: Dictionary = document.validate()
	if not result.ok: _status.text = "试玩前需要通过结构校验。"; return
	_play(result.definition)

func _play(data: Dictionary) -> void:
	if _solving:
		_status.text = "请先取消求解，再进入试玩。"
		return
	_scroll.hide()
	_game = Game.new()
	_game.level_definition = data.duplicate(true)
	_game.campaign_mode = true
	_game.final_level = true
	_game.demo_mode = true
	_game.editor_mode = true
	_game.chapter_title = "自定义关卡"
	_score_error = ""
	_game.session_updated.connect(_record_custom)
	_game.navigation_requested.connect(func(target: String) -> void:
		if target == "retry_save": _record_custom(_game._session)
		else: _return_from_play())
	add_child(_game)
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _return_from_play() -> void:
	if not _score_error.is_empty():
		_pending = _close_play
		_confirm.dialog_text = "自定义成绩尚未保存，可取消后重试。确认返回编辑器并放弃此次未保存成绩？"
		_confirm.popup_centered()
		return
	_close_play()

func _close_play() -> void:
	if is_instance_valid(_game):
		remove_child(_game)
		_game.queue_free()
	_game = null
	_score_error = ""
	_scroll.show()
	_refresh_list()
	_status.text = "已返回原草稿，试玩没有修改编辑数据。"

func _record_custom(session: RefCounted) -> void:
	if session.state.completed:
		var result: Dictionary = repository.record_completion(session)
		_score_error = "" if result.ok else result.error
		if result.ok: _proof_panel.capture(session.definition, session.commands)
	else:
		_score_error = ""
	if is_instance_valid(_game): _game.show_save_status(_score_error)

func _solve() -> void:
	if _solving: return
	var checked: Dictionary = document.validate()
	if not checked.ok:
		_solve_status.text = "请先修复结构错误。"
		return
	var snapshot: Dictionary = document.export_definition()
	_search_definition = snapshot.duplicate(true)
	_solver = Solver.new()
	_solving = true
	_solve_status.text = "正在搜索，可随时取消。"
	_solve_timer.start()
	var result: Dictionary = await _solver.solve(snapshot)
	_solve_timer.stop()
	_solving = false
	if not _pending_exit.is_empty():
		var target: String = _pending_exit
		_pending_exit = ""
		request_exit(target)
		return
	if snapshot != document.export_definition():
		_solve_status.text = "草稿已改变，旧搜索结果不适用于当前布局。"
		return
	_checked_definition = snapshot.duplicate(true)
	_solve_status.text = {"solved": "找到解", "unsolvable": "无解", "unknown": "未知", "invalid": "结构错误", "unsupported": "尚不支持"}[result.status] + "：" + result.reason
	if result.status == "solved":
		_solve_status.text += "  见证%d动作，已展开%d局面。" % [result.commands.size(), result.explored]
		await _proof_panel.capture(snapshot, result.commands)

func _exit_tree() -> void:
	if is_instance_valid(_grid): _grid.finish_stroke()
	if _solving: _solver.cancel()

func _same_draft(data: Dictionary) -> bool:
	var current: Dictionary = document.export_definition()
	var captured: Dictionary = data.duplicate(true)
	current.erase("witness")
	captured.erase("witness")
	return current == captured

func _open_replay(data: Dictionary, commands: Array) -> void:
	if _solving or is_instance_valid(_game) or is_instance_valid(_replay_view): return
	_scroll.hide()
	_replay_view = Replay.new()
	_replay_view.definition = data.duplicate(true)
	_replay_view.commands = commands.duplicate(true)
	_replay_view.closed.connect(func() -> void:
		var old: Control = _replay_view
		_replay_view = null
		remove_child(old)
		old.queue_free()
		_scroll.show())
	add_child(_replay_view)
	_replay_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
