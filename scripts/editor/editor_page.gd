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
const TOOLS: Array[String] = ["air", "stone", "wall", "breakable", "actor", "box", "goal", "rock", "jet", "spring", "ice", "portal", "glue", "lava", "water_box", "frost", "fire_box", "pond", "ice_box", "metal_box", "magnet_attract", "magnet_repel", "heavy_box", "strong_actor", "power_charge", "wall_bomb", "ladder", "station_spring", "station_glue", "station_magnet", "station_wall_bomb", "station_power_push", "glue_split"]
const NAMES: Array[String] = ["擦除", "地板石块", "墙", "可破坏支撑", "角色", "箱子", "目标点", "落石", "喷口", "弹簧墙", "冰面", "传送格", "粘胶", "岩浆", "水箱", "冰障", "火箱", "水格", "冰箱", "金属箱", "吸引磁体", "排斥磁体", "重箱", "强力角色", "强化补给", "炸弹补给", "墙梯面", "弹射操作位", "胶操作位", "磁力操作位", "起爆操作位", "强化操作位", "拆胶面"]
var save_directory: String = "user://custom_levels"
var document: Document
var repository: RefCounted
var _binding_station: String = ""
var _impact_enabled: CheckButton
var _proof_panel: Control
var _replay_view: Control
var _workspace: VBoxContainer
var _palette_buttons: Array[Button] = []
var _basic_buttons: Dictionary = {}
var _palette_tabs: TabContainer
var _coordinate: Label
var _grid: Control
var _view: Control
var _initial_preview_status: Label
var _status: Label
var _dirty_mark: Label
var _title: LineEdit
var _layer: SpinBox
var _width: SpinBox
var _depth: SpinBox
var _tag: OptionButton
var _tag_fields: HBoxContainer
var _power_permission: CheckButton
var _power_amount: SpinBox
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
var _scroll: MarginContainer
var _tools_panel: VBoxContainer
var _properties_panel: ScrollContainer
var _property_content: VBoxContainer
var _direction_fields: HBoxContainer
var _preview_original: CheckButton
var _compact: bool = false
var _format_automatic: bool = false
var _zoom: HSlider
var _zoom_label: Label
var _solver: RefCounted
var _solving: bool = false
var _solve_status: Label
var _solve_timer: Timer
var _pending_exit: String = ""
var _search_definition: Dictionary = {}
var _checked_definition: Dictionary = {}
var _score_error: String = ""
var _brush_help: Label
var _canvas_scroll_queued: bool = false
var _pending_canvas_scroll: Vector2 = Vector2.ZERO
var _zoom_document_id: String = ""
const BRUSH_HELP: Dictionary = {
	"stone":"填入实体方块。平面关卡的地板放在高度-1，玩家、箱子和目标点放在高度0；抬高地板即可搭建台阶。",
	"wall":"填入不可穿过的墙。墙与地板都是实体；墙只有设置梯子的一面能攀登。",
	"actor":"放置玩家角色。地图上已有角色时会移动它；角色脚下需要地板或可站立物体。",
	"box":"放置普通箱子。每只箱子都要有同图形的目标点；可在现有箱子上修改图形。",
	"goal":"放在玩家可站立的格子上，可与箱子或角色同格。箱子与目标点图形相同才算归位。",
	"air":"擦除当前高度这一格的内容。拖动可连续擦除，撤销会恢复整笔操作。",
	"spring":"装在实体方块侧面，朝向是弹射方向。箱子接触推板会自动弹射；射程与承载可在下方调整。",
	"glue":"装在实体方块侧面，前方两个槽位各有箱子时会自动粘合，使用一次后失效。",
	"glue_split":"装在实体方块侧面，将占据双槽的粘合箱组拆开。此面同样只能使用一次。",
	"magnet_attract":"装在实体方块侧面，持续吸引正前方同高度的金属箱；墙壁与其他物体会挡住吸引路径。",
	"portal":"在同一高度放置两个同组传送格。配对名称相同才能连通；只放一端时可保存草稿。",
	"ice":"铺在可站立的地面上，进入后会沿原方向滑行；用墙、箱子或普通地面安排停靠点。",
	"ladder":"放在实体墙面上，朝向表示可攀登的一侧；上下落脚处应留出安全空间。",
	"lava":"危险实体，玩家不能直接踏入。可用水箱冷却，或用安全的上层结构跨过。",
	"pond":"危险水格。冰箱可把它冻成可滑行的冰面；玩家不能直接走入水中。",
	"frost":"冰障会阻挡去路；火箱相邻时可以融化，地面的滑行冰面不会因此消失。",
	"breakable":"可破坏的支撑方块；破坏后上方物体会下落。外边框不能使用这种方块。",
	"water_box":"水箱能冷却相邻岩浆。图形、重量与金属属性是额外特性，仍需运到匹配目标。",
	"fire_box":"火箱能融化相邻冰障，也会将冻住的水格融回危险水面。火、冰同时作用于同一格时，会抵消这一次转换。",
	"ice_box":"冰箱能冻结相邻水格。冻结后的地面可通行，并会让物体沿原方向滑动。",
	"metal_box":"金属箱会受到磁体吸引；可与元素属性组合。请留意磁体射程内的运输顺序。",
	"heavy_box":"重箱需要更大的推动力量。可与不同元素或金属属性组合，重量显示在箱体上。"
}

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
	if label in ["撤销","重做","保存草稿"]:
		button.tooltip_text = {"撤销":"撤销地图编辑 · Ctrl+Z", "重做":"重做地图编辑 · Ctrl+Y / Ctrl+Shift+Z", "保存草稿":"保存当前草稿 · Ctrl+S"}[label]
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(func() -> void:
		if is_instance_valid(_grid): _grid.finish_stroke()
		callback.call())
	parent.add_child(button)
	return button

func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _unhandled_key_input(event: InputEvent) -> void:
	# 只处理GUI尚未消费的快捷键，让名称和数值输入保留原生文本撤销。
	if not event is InputEventKey or not event.pressed or event.echo or not event.ctrl_pressed or event.alt_pressed: return
	if _game != null or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree(): return
	if _confirm.visible or _import_dialog.visible or _export_dialog.visible: return
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if code not in [KEY_Z,KEY_Y,KEY_S]: return
	get_viewport().set_input_as_handled()
	_grid.finish_stroke()
	if code == KEY_S:
		_save_draft()
		return
	var redo: bool = code == KEY_Y or event.shift_pressed
	var changed: bool = document.redo() if redo else document.undo()
	_refresh()
	_status.text = ("已重做。" if redo else "已撤销。") if changed else ("没有可重做的编辑。" if redo else "没有可撤销的编辑。")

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
	_scroll = MarginContainer.new()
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
	_title.custom_minimum_size.x = 120
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_button(row, "检查布局", _validate)
	_button(row, "保存草稿", _save_draft)
	_button(row, "恢复草稿", func() -> void: _discard_then(_restore_draft))
	_button(row, "加入自定义关卡", _save_level)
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
		else: _status.text = "导出前请先检查布局并修复问题；未完成的布局可以保存为草稿。")
	row = _row(_workspace)
	_label(row, "绘制高度层")
	_layer = _spin(row, -1, 4, 0)
	_layer.tooltip_text = "当前绘制的高度。平面关卡：地板-1，玩家、箱子和目标点0。"
	_layer.value_changed.connect(func(_value: float) -> void: _refresh())
	_power_permission = CheckButton.new()
	_power_permission.text = "强化许可"
	advanced.add_child(_power_permission)
	_power_amount = SpinBox.new()
	_power_amount.min_value = 0
	_power_amount.max_value = 9
	_power_amount.tooltip_text = "初始强化补给数量"
	advanced.add_child(_power_amount)
	_power_permission.toggled.connect(func(enabled: bool) -> void: _configure_power(enabled, int(_power_amount.value)))
	_power_amount.value_changed.connect(func(value: float) -> void: _configure_power(_power_permission.button_pressed, int(value)))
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
	_zoom.min_value = 4
	_zoom.max_value = 48
	_zoom.step = 1
	_zoom.value = 32
	_zoom.custom_minimum_size.x = 100
	_zoom.value_changed.connect(func(_value: float) -> void:
		_grid.display(document.export_definition(), int(_layer.value), _zoom.value)
		if _zoom_label != null: _zoom_label.text = "%d%%" % roundi(_zoom.value / 32.0 * 100.0))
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
	_label(spring_row, "运输射程")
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
	grid_scroll.custom_minimum_size = Vector2(240, 120)
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(grid_scroll)
	_grid = BuildCanvas.new()
	_grid.tooltip_text = "左键拖动布置，右键擦除。滚轮缩放，按住中键拖动画布。"
	grid_scroll.add_child(_grid)
	grid_scroll.mouse_force_pass_scroll_events = false
	_grid.zoom_requested.connect(_zoom_canvas)
	_grid.pan_requested.connect(func(delta: Vector2) -> void:
		grid_scroll.scroll_horizontal -= roundi(delta.x)
		grid_scroll.scroll_vertical -= roundi(delta.y)
		if _canvas_scroll_queued: _pending_canvas_scroll -= delta)
	_grid.stroke_started.connect(document.begin_stroke)
	_grid.stroke_ended.connect(document.end_stroke)
	_grid.stroke_cancelled.connect(func() -> void:
		document.cancel_stroke()
		_refresh()
		_status.text = "已取消当前笔划。")
	_grid.painted.connect(_place)
	_grid.hovered.connect(func(cell: Vector3i) -> void: _coordinate.text = "x=%d  y=%d  高度=%d · 左键布置 / 右键擦除" % [cell.x, cell.y, cell.z])
	_view = Board.new()
	_view.custom_minimum_size = Vector2(240, 180)
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_view)
	_status = _label(_workspace, "先放地板、角色、箱子和目标点，再检查布局或试玩；随时可以保存草稿。")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 0
	_solve_status = _label(_workspace, "可解性：尚未检查。预算3000局面/2秒，超限为未知。")
	_solve_timer = Timer.new()
	_solve_timer.wait_time = 0.1
	_solve_timer.timeout.connect(func() -> void:
		if _solving: _solve_status.text = "正在搜索：已展开%d局面，可取消。" % _solver.explored)
	add_child(_solve_timer)
	_label(_workspace, "圆环目标可与货箱/角色共格；角色笔刷移动唯一角色。")
	_label(_workspace, "左侧摆放方块，右侧查看全图。试玩不会改动草稿。")
	_initial_preview_status = _label(_workspace, "")
	_initial_preview_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	_fix_workspace(body, grid_scroll, advanced, file_row)


# 只调整控件归属，不改变Document的工具索引、历史或导入协议。
func _fix_workspace(body: HBoxContainer, grid_scroll: ScrollContainer, advanced: VBoxContainer, file_row: HBoxContainer) -> void:
	var old_rows: Array[Node] = _workspace.get_children()
	var top := _row(_workspace)
	_workspace.move_child(top, 0)
	_button(top, "完整工具分类", func() -> void: _tools_panel.visible = not _tools_panel.visible)
	_button(top, "文件 / 高级", func() -> void: advanced.visible = not advanced.visible; _properties_panel.show())
	_button(top, "属性", func() -> void: _properties_panel.visible = not _properties_panel.visible)
	_button(top, "保存草稿", _save_draft)
	_button(top, "试玩", _play_draft)
	_button(top, "返回主菜单", func() -> void: request_exit("menu"))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tools_panel = VBoxContainer.new()
	_tools_panel.custom_minimum_size.x = 250
	body.add_child(_tools_panel)
	body.move_child(_tools_panel, 0)
	_palette_tabs.reparent(_tools_panel)
	_properties_panel = ScrollContainer.new()
	_properties_panel.custom_minimum_size.x = 280
	_properties_panel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_properties_panel)
	_property_content = VBoxContainer.new()
	_property_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_properties_panel.add_child(_property_content)
	_label(_property_content, "画笔属性")
	_brush_help = _label(_property_content, "")
	_brush_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_brush_help.custom_minimum_size.x = 220
	_brush_help.add_theme_font_size_override("font_size",15)
	_brush_help.add_theme_color_override("font_color",Color("b4c9c8"))
	_direction_fields = _row(_property_content)
	_label(_direction_fields, "朝向")
	_direction.reparent(_direction_fields)
	for fields: HBoxContainer in [_tag_fields, _spring_fields, _portal_fields, _glue_fields]:
		fields.reparent(_property_content)
		# 原横向字段逐个换行，属性栏不撑宽工作区。
		var column := VBoxContainer.new()
		fields.add_child(column)
		for child: Node in fields.get_children():
			if child != column: child.reparent(column)
		for label: Node in column.get_children():
			if label is Label:
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				label.custom_minimum_size.x = 220
	var preview_toggle := CheckButton.new()
	preview_toggle.text = "3D只读预览"
	_property_content.add_child(preview_toggle)
	_view.reparent(_property_content)
	_view.hide()
	preview_toggle.toggled.connect(func(enabled: bool) -> void: _view.visible = enabled)
	_preview_original = CheckButton.new()
	_preview_original.text = "原始摆放（关闭看开场结果）"
	_property_content.add_child(_preview_original)
	_preview_original.toggled.connect(func(_enabled: bool) -> void: _refresh())
	_initial_preview_status.reparent(_property_content)
	advanced.reparent(_property_content)
	# 高级区保留全部原文件操作、列表、解法与设置。
	for node: Node in old_rows:
		if node in [body, _palette_tabs, _coordinate, _initial_preview_status, advanced]: continue
		if node.get_parent() == _workspace: node.reparent(advanced)
	_status.reparent(_workspace)
	_status.max_lines_visible = 2
	_workspace.move_child(_coordinate, 1)
	var layer_bar := _row(_workspace)
	_workspace.move_child(layer_bar, 1)
	_label(layer_bar, "高度")
	_layer.reparent(layer_bar)
	_label(layer_bar, "缩放")
	_zoom.reparent(layer_bar)
	_zoom_label = _label(layer_bar, "100%")
	_zoom_label.custom_minimum_size.x = 48
	_button(layer_bar, "总览", _fit_canvas).tooltip_text = "适应画布：显示完整地图，不修改草稿。"
	_button(layer_bar, "100%", _reset_canvas_view).tooltip_text = "恢复每格32像素，保留当前视图中心。"
	_zoom.tooltip_text = "也可在画布内使用滚轮缩放，中键拖动查看地图。"
	_tool.reparent(layer_bar)
	# 文件行原来过宽；仅二级区纵向排列。
	for node: Node in advanced.get_children():
		if node is HBoxContainer:
			var column := VBoxContainer.new()
			node.add_child(column)
			for child: Node in node.get_children():
				if child != column: child.reparent(column)
	for nested: Node in advanced.find_children("*", "HBoxContainer", true, false):
		var column := VBoxContainer.new()
		nested.add_child(column)
		for child: Node in nested.get_children():
			if child != column: child.reparent(column)
	for label: Node in advanced.find_children("*", "Label", true, false):
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 0
	file_row.visible = true
	resized.connect(_adapt_workspace)
	for button: Node in find_children("*","Button",true,false):
		if button.text in ["撤销","重做"]:
			button.reparent(top)
			top.move_child(button,3 if button.text == "撤销" else 4)
	_title.reparent(layer_bar)
	_title.custom_minimum_size.x = 180
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.tooltip_text = "关卡名称；离开输入框后应用。"
	_title.text_changed.connect(func(_value: String) -> void: _refresh_name_mark())
	_title.focus_exited.connect(_rename)
	_title.text_submitted.connect(func(_name: String) -> void: _rename())
	_dirty_mark = _label(layer_bar,"未保存")
	# 常用画笔独立于可收起的分类栏，窄窗口也无需寻找标签。
	var basics := HFlowContainer.new()
	_workspace.add_child(basics)
	_workspace.move_child(basics, 3)
	for index: int in [1, 2, 4, 5, 6, 0]:
		var button := Button.new()
		button.text = "地板" if index == 1 else NAMES[index]
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(100, 52)
		_style_brush_button(button)
		button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		button.tooltip_text = "目标点：箱子推到这里即可归位；可与箱子或角色共格。" if index == 6 else NAMES[index]
		basics.add_child(button)
		button.draw.connect(func() -> void: BuildCanvas.draw_tool(button, Rect2(6, (button.size.y - 26) * 0.5, 26, 26), TOOLS[index]))
		button.pressed.connect(func() -> void:
			_grid.finish_stroke()
			_binding_station = ""
			_tool.select(index)
			_sync_palette())
		_basic_buttons[index] = button
	_sync_palette()
	_adapt_workspace()

func _adapt_workspace() -> void:
	var compact: bool = size.x < 1100
	if compact != _compact:
		_compact = compact
		_properties_panel.visible = not compact
		_tools_panel.visible = not compact

func _zoom_canvas(steps: int, anchor: Vector2) -> void:
	_set_canvas_zoom(_zoom.value+steps*4.0,anchor)

func _set_canvas_zoom(wanted: float, anchor: Vector2) -> void:
	var before: float = _zoom.value
	var after: float = clampf(wanted,_zoom.min_value,_zoom.max_value)
	if is_equal_approx(before,after): return
	var scroll: ScrollContainer = _grid.get_parent() as ScrollContainer
	var offset := Vector2(scroll.scroll_horizontal,scroll.scroll_vertical)
	var id: String = str(document.definition.id)
	if _canvas_scroll_queued and _zoom_document_id != id: _canvas_scroll_queued = false
	var projected_offset: Vector2 = _pending_canvas_scroll if _canvas_scroll_queued else offset
	# 一帧可能收到多个滚轮事件；容器尚未滚动时，也要使用上次排队的虚拟偏移。
	_pending_canvas_scroll = projected_offset + (anchor + projected_offset - offset) * (after / before - 1.0)
	_zoom_document_id = id
	_zoom.value = after
	_grid.input_offset = _pending_canvas_scroll-offset
	# 等容器更新滚动范围后再固定指针下的格子；不进入Document历史。
	if not _canvas_scroll_queued:
		_canvas_scroll_queued = true
		call_deferred("_restore_canvas_scroll")

func _fit_canvas() -> void:
	_grid.finish_stroke()
	_canvas_scroll_queued = false
	_grid.input_offset = Vector2.ZERO
	var scroll: ScrollContainer = _grid.get_parent() as ScrollContainer
	var bounds: Dictionary = document.definition.maps[0].bounds
	# 预留滚动条及边缘空间，向下取整保证所有边界格可见。
	var available: Vector2 = scroll.size - Vector2(20, 20)
	var fitted: float = minf(available.x / int(bounds.width), available.y / int(bounds.depth))
	_zoom.value = clampf(floorf(fitted), _zoom.min_value, 32.0)
	scroll.scroll_horizontal = 0
	scroll.scroll_vertical = 0

func _reset_canvas_view() -> void:
	_grid.finish_stroke()
	var scroll: ScrollContainer = _grid.get_parent() as ScrollContainer
	var center: Vector2 = Vector2(scroll.scroll_horizontal, scroll.scroll_vertical) + scroll.size * 0.5
	_set_canvas_zoom(32.0,center)

func _restore_canvas_scroll() -> void:
	if not _canvas_scroll_queued: return
	_canvas_scroll_queued = false
	if is_instance_valid(_grid): _grid.input_offset = Vector2.ZERO
	if not is_instance_valid(_grid) or not _grid.is_inside_tree() or str(document.definition.id) != _zoom_document_id: return
	var scroll: ScrollContainer = _grid.get_parent() as ScrollContainer
	scroll.scroll_horizontal = roundi(_pending_canvas_scroll.x)
	scroll.scroll_vertical = roundi(_pending_canvas_scroll.y)

func _cancel_canvas_navigation() -> void:
	_canvas_scroll_queued = false
	if is_instance_valid(_grid):
		_grid.finish_stroke()
		_grid.input_offset = Vector2.ZERO

func _refresh() -> void:
	if _dirty_mark != null: _dirty_mark.text = "未保存" if document.is_dirty() or _has_pending_name() else "已保存"
	if _power_permission != null and not document.export_definition().is_empty():
		var data: Dictionary = document.export_definition()
		_power_permission.set_pressed_no_signal(data.actors.any(func(a: Dictionary) -> bool: return a.abilities.has("power_push")))
		_power_amount.set_value_no_signal(data.initial_inventory[data.active_actor_id].power_charge)
	var data: Dictionary = document.export_definition()
	if _solving and data != _search_definition:
		_solver.cancel()
	elif not _solving and not _checked_definition.is_empty() and data != _checked_definition:
		_checked_definition = {}
		_solve_status.text = "可解性：草稿已改变，需要重新检查。"
	_impact_enabled.set_pressed_no_signal(data.required_features.has("impact_breaking"))
	_title.text = data.title
	_refresh_name_mark()
	var bounds: Dictionary = data.maps[0].bounds
	_layer.set_block_signals(true)
	_layer.min_value = int(bounds.min_h)
	_layer.max_value = int(bounds.min_h) + int(bounds.height) - 1
	_layer.value = clampf(_layer.value, _layer.min_value, _layer.max_value)
	_layer.set_block_signals(false)
	_proof_panel.refresh()
	_grid.display(data, int(_layer.value), _zoom.value)
	_coordinate.text = "高度=%d · %s · 左键拖动 / 右键擦除 · 整笔撤销" % [int(_layer.value), NAMES[_tool.selected]]
	var normalized: Dictionary = Rules.build_initial_state(data)
	_initial_preview_status.visible = data.required_features.has("automatic_mechanisms")
	if normalized.has("initial_error"):
		_initial_preview_status.text = "开场自动机关无法稳定：%s。请修改布局，当前不能发布。" % str(normalized.initial_error)
	else:
		_initial_preview_status.text = "预览显示机关触发后的样子，已有%d处胶面被使用。可切换查看原始摆放。" % normalized.get("automatic_consumed", []).size()
	_view.display(data, _raw_preview(data) if _preview_original.button_pressed else normalized)
	_group_palette(data.required_features.has("automatic_mechanisms"))
	_sync_palette()

func _build_palette() -> void:
	_palette_tabs = TabContainer.new()
	_palette_tabs.custom_minimum_size.y = 100
	_palette_tabs.get_tab_bar().scrolling_enabled = true
	_palette_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_workspace.add_child(_palette_tabs)
	_palette_buttons.resize(TOOLS.size())
	for category: String in ["地形", "物体", "机关", "操作位"]:
		var scroll := ScrollContainer.new()
		scroll.name = category
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_palette_tabs.add_child(scroll)
		var cards := GridContainer.new()
		cards.columns = 1
		cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(cards)
		var indices: Array = {"地形": [0, 1, 2, 3, 13, 15, 17], "物体": [4, 5, 6, 14, 16, 18, 19, 22, 23, 24, 25], "机关": [7, 8, 9, 10, 11, 12, 20, 21, 26, 32], "操作位": [27, 28, 29, 30, 31]}[category]
		for index: int in indices:
			var button := Button.new()
			button.text = "\n" + NAMES[index]
			button.toggle_mode = true
			_style_brush_button(button)
			button.custom_minimum_size = Vector2(112, 64)
			button.add_theme_font_size_override("font_size", 16)
			button.alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.tooltip_text = NAMES[index] + "：拖动连续布置"
			cards.add_child(button)
			button.draw.connect(func() -> void: BuildCanvas.draw_tool(button, Rect2((button.size.x - 28) * 0.5, 4, 28, 28), TOOLS[index]))
			button.pressed.connect(func() -> void:
				_grid.finish_stroke()
				_binding_station = ""
				_tool.select(index)
				_sync_palette())
			_palette_buttons[index] = button
			if TOOLS[index] == "lava": button.tooltip_text = "实心承重岩浆；站在其上危险，六面接触水箱后冷却成石块。"
			if TOOLS[index] == "water_box": button.tooltip_text = "水元素箱：六面接触冷却岩浆，不消耗水箱。"
	_sync_palette()
	_palette_tabs.tab_changed.connect(_select_palette_tab)

func _style_brush_button(button: Button) -> void:
	# 持续选中与鼠标悬停分开：亮边框和勾号在指针移开后仍可辨认。
	var selected: StyleBoxFlat = Style.panel(Color("335449"),12)
	selected.border_color = Color("efc77f")
	selected.set_border_width_all(2)
	button.add_theme_stylebox_override("pressed",selected)
	button.add_theme_stylebox_override("hover_pressed",selected)
	button.draw.connect(func() -> void:
		if not button.button_pressed: return
		var corner := Vector2(button.size.x-16,6)
		button.draw_line(corner+Vector2(0,3),corner+Vector2(3,6),Color("fff0c9"),2,true)
		button.draw_line(corner+Vector2(3,6),corner+Vector2(9,0),Color("fff0c9"),2,true))

func _raw_preview(data: Dictionary) -> Dictionary:
	var original: Dictionary = data.duplicate(true)
	original.required_features.erase("automatic_mechanisms")
	return Rules.build_initial_state(original)

func _group_palette(automatic: bool) -> void:
	if automatic == _format_automatic: return
	_format_automatic = automatic
	var groups: Array = [[0,1,2,3,13,15,17], [4,5,14,16,18,19,22,23], [7,8,9,10,11,12,20,21,26,27,28,29,31,32], [6,24,25,30]] if automatic else [[0,1,2,3,13,15,17], [4,5,6,14,16,18,19,22,23,24,25], [7,8,9,10,11,12,20,21,26,32], [27,28,29,30,31]]
	for category: int in range(4):
		_palette_tabs.set_tab_title(category, (["地形与支撑", "角色与箱子", "自动机关", "目标点与补给"] if automatic else ["地形与支撑", "角色、箱子与目标点", "机关与传送", "操作位与技能"])[category])
		var cards: Node = _palette_tabs.get_child(category).get_child(0)
		for index: int in groups[category]:
			_palette_buttons[index].reparent(cards)
	if (automatic and _tool.selected in [21,27,28,29,31]) or (not automatic and _tool.selected == 32): _tool.select(0)

func _select_palette_tab(index: int) -> void:
	var scroll: Node = _palette_tabs.get_child(index)
	if _palette_buttons[_tool.selected].get_parent().get_parent() == scroll: return
	if _grid != null: _grid.finish_stroke()
	_binding_station = ""
	var first: Button = scroll.get_child(0).get_child(0) as Button
	_tool.select(_palette_buttons.find(first))
	_sync_palette()

func _sync_palette() -> void:
	if _brush_help != null:
		var tool: String = TOOLS[_tool.selected]
		_brush_help.text = str(BRUSH_HELP.get(tool,"选择朝向和相关属性后，在当前高度的格子上放置。试玩会检查地面支撑与机关布置。"))
	if _palette_tabs != null and _palette_buttons[_tool.selected] != null:
		var selected_tab: Node = _palette_buttons[_tool.selected].get_parent().get_parent()
		_palette_tabs.current_tab = selected_tab.get_index()
	if _coordinate != null: _coordinate.text = "高度=%d · %s · 左键拖动 / 右键擦除 · 整笔撤销" % [int(_layer.value), NAMES[_tool.selected]]
	_tag.disabled = TOOLS[_tool.selected] not in ["box", "goal", "water_box", "fire_box", "ice_box", "metal_box", "heavy_box"]
	_tag_fields.visible = not _tag.disabled
	_portal_fields.visible = TOOLS[_tool.selected] == "portal"
	_glue_fields.visible = TOOLS[_tool.selected] == "glue"
	_spring_fields.visible = TOOLS[_tool.selected] == "spring" or (TOOLS[_tool.selected] == "magnet_attract" and document.definition.required_features.has("automatic_mechanisms"))
	var automatic: bool = document.definition.get("required_features", []).has("automatic_mechanisms")
	if not automatic and _brush_help != null:
		var operation: String = "在操作位按E" if document.definition.required_features.has("explicit_controls") else "在作用面旁按E"
		var manual_help: Dictionary = {
			"spring":operation+"触发弹射。箭头表示弹射方向，可调整射程与承载。",
			"glue":operation+"连接或解除。可选择组合胶台或固定胶墙；回合设为0时持续生效。",
			"magnet_attract":operation+"吸引同高金属箱。墙体和普通箱会阻挡磁力路径。",
			"magnet_repel":operation+"排斥同高金属箱。箭头表示磁力作用方向。"
		}
		if manual_help.has(TOOLS[_tool.selected]): _brush_help.text = manual_help[TOOLS[_tool.selected]]
	_glue_fields.visible = _glue_fields.visible and not automatic
	_spring_capacity.visible = TOOLS[_tool.selected] == "spring"
	if _spring_capacity.get_parent().get_child_count() > 2: _spring_capacity.get_parent().get_child(2).visible = _spring_capacity.visible
	if _direction_fields != null: _direction_fields.visible = TOOLS[_tool.selected] in ["jet", "spring", "glue", "glue_split", "magnet_attract", "magnet_repel", "ladder"]
	_impact_enabled.visible = not automatic
	for index: int in _basic_buttons:
		_basic_buttons[index].set_pressed_no_signal(index == _tool.selected)
	for index: int in range(_palette_buttons.size()):
		_palette_buttons[index].visible = (index not in [21,27,28,29,31]) if automatic else index != 32
		_palette_buttons[index].set_pressed_no_signal(index == _tool.selected)

func _place(cell: Vector3i, erase: bool) -> void:
	if not erase and TOOLS[_tool.selected].begins_with("station_"):
		_station_click(cell)
		return
	var result: Dictionary = document.place(cell, "air" if erase else TOOLS[_tool.selected], ["R", "D", "L", "U"][_direction.selected], int(_spring_range.value), int(_spring_capacity.value), _portal_pair.text, ("bond" if document.definition.required_features.has("automatic_mechanisms") else ["bond", "anchor"][_glue_mode.selected]), int(_glue_turns.value), Document.TAGS[_tag.selected])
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
	if TOOLS[_tool.selected].begins_with("station_"):
		_station_click(position)
		return
	var result: Dictionary = document.paint(position, TOOLS[_tool.selected], ["R", "D", "L", "U"][_direction.selected], int(_spring_range.value), int(_spring_capacity.value), _portal_pair.text, ("bond" if document.definition.required_features.has("automatic_mechanisms") else ["bond", "anchor"][_glue_mode.selected]), int(_glue_turns.value), Document.TAGS[_tag.selected])
	_status.text = "已绘制；草稿尚未保存。" if result.ok else str(result.get("error", "无法绘制。"))
	_refresh()

func _has_pending_name() -> bool:
	return _title != null and _title.text != document.definition.title

func _refresh_name_mark() -> void:
	if _dirty_mark != null: _dirty_mark.text = "未保存" if document.is_dirty() or _has_pending_name() else "已保存"

func _apply_pending_name() -> bool:
	if _title.text == document.definition.title: return true
	var result: Dictionary = document.set_title(_title.text)
	if not result.ok:
		_status.text = str(result.get("error","名称无效。"))
		return false
	_refresh()
	return true

func _rename() -> void:
	if is_queued_for_deletion(): return
	if _apply_pending_name(): _status.text = "名称已更新。"

func _new() -> void:
	_cancel_canvas_navigation()
	document.new_level(int(_width.value), int(_depth.value))
	_layer.value = 0
	_refresh()
	_status.text = "已新建草稿。"

func _discard_then(callback: Callable) -> void:
	_refresh_name_mark()
	if not document.is_dirty() and not _has_pending_name() and _score_error.is_empty(): callback.call(); return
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
	_status.text = "布局检查通过。接下来可以试玩，或检查可解性。" if result.ok else "\n".join(PackedStringArray(result.errors))

func _save_draft() -> void:
	if not _apply_pending_name(): return
	var result: Dictionary = repository.save_draft(document.export_definition())
	if result.ok: document.mark_saved()
	if _dirty_mark != null: _dirty_mark.text = "未保存" if document.is_dirty() or _has_pending_name() else "已保存"
	_status.text = "草稿已保存，可继续编辑。" if result.ok else result.error

func _restore_draft() -> void:
	var result: Dictionary = repository.load_draft()
	var recovered: bool = bool(result.get("recovered", false))
	if result.ok: result = document.load_draft(result.definition)
	if result.ok: _cancel_canvas_navigation()
	_status.text = ("主草稿不可用，已从有效备份恢复。" if recovered else "草稿已恢复。") if result.ok else str(result.get("error", "无法恢复草稿。"))
	_refresh()

func _save_level() -> void:
	if not _apply_pending_name(): return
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
	if _dirty_mark != null: _dirty_mark.text = "未保存" if document.is_dirty() or _has_pending_name() else "已保存"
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
	if result.ok: _cancel_canvas_navigation()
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
	if not result.ok: _status.text = "请先检查布局并修复问题，再开始试玩。"; return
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
	_solve_status.text = {"solved": "找到解", "unsolvable": "无解", "unknown": "未知", "invalid": "布局有误", "unsupported": "尚不支持"}[result.status] + "：" + result.reason
	if result.status == "solved":
		_solve_status.text += "  解法共%d步，已搜索%d种局面。" % [result.commands.size(), result.explored]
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

func _configure_power(permitted: bool, amount: int) -> void:
	var result: Dictionary = document.configure_power(permitted, amount)
	_status.text = "强化许可与初始补给已更新。" if result.ok else "\n".join(PackedStringArray(result.errors))
	_refresh()

func _station_click(cell: Vector3i) -> void:
	var action: String = TOOLS[_tool.selected].trim_prefix("station_")
	var result: Dictionary
	if not _binding_station.is_empty():
		result = document.bind_station(_binding_station, cell)
		if result.ok: _binding_station = ""
	else:
		result = document.place_station(cell, action)
		if result.ok and action != "power_push":
			for station: Dictionary in document.definition.stations:
				if station.position == [cell.x,cell.y,cell.z]: _binding_station = station.id
	_status.text = ("点击同高相邻目标完成绑定。" if not _binding_station.is_empty() else "操作位已配置。") if result.ok else "；".join(PackedStringArray(result.errors))
	_refresh()
