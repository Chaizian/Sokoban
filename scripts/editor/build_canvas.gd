extends Control
## 只负责绘制与指针采样；文档通过信号接受编辑意图。
signal painted(cell: Vector3i, erase: bool)
signal stroke_started
signal stroke_cancelled
signal stroke_ended
signal hovered(cell: Vector3i)
signal zoom_requested(steps: int, anchor: Vector2)
signal pan_requested(delta: Vector2)
var definition: Dictionary = {}
var layer: int = 0
var cell_size: float = 32.0
var input_offset: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _erase: bool = false
var _last: Vector2i = Vector2i(-1, -1)
var _hover: Vector2i = Vector2i(-1, -1)
var _visited: Dictionary = {}
var _panning: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func() -> void:
		_hover = Vector2i(-1, -1)
		finish_stroke()
		queue_redraw())
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			_panning = false
			finish_stroke())

func display(data: Dictionary, height: int, zoom: float) -> void:
	if height != layer or zoom != cell_size: finish_stroke()
	definition = data
	layer = height
	cell_size = zoom
	var bounds: Dictionary = data.maps[0].bounds
	custom_minimum_size = Vector2(int(bounds.width), int(bounds.depth)) * cell_size
	queue_redraw()

func finish_stroke() -> void:
	if not _dragging: return
	_dragging = false
	_last = Vector2i(-1, -1)
	_visited.clear()
	stroke_ended.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_panning = false
		finish_stroke()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE and _panning:
		_panning = false
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
		_panning = false
	if event is InputEventMouseMotion and _panning:
		pan_requested.emit(event.relative)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE and _dragging:
		_dragging = false
		_last = Vector2i(-1,-1)
		_visited.clear()
		stroke_cancelled.emit()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and not event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if get_viewport().gui_get_hovered_control() == self:
			# 全局输入阶段使用本次释放事件的位置，避免系统指针缓存较旧时补出长线。
			_sample(get_global_transform_with_canvas().affine_inverse() * event.position)
		finish_stroke()

func _gui_input(event: InputEvent) -> void:
	if definition.is_empty(): return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		finish_stroke()
		zoom_requested.emit(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1,event.position)
		accept_event()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		finish_stroke()
		_panning = event.pressed
		accept_event()
		return
	if _panning:
		# 导航期间的左/右键不能开启画笔，松开中键后也必须重新按下才能绘制。
		accept_event()
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if event.pressed:
			finish_stroke()
			_dragging = true
			_erase = event.button_index == MOUSE_BUTTON_RIGHT
			stroke_started.emit()
			_sample(event.position)
		else: finish_stroke()
		accept_event()
	elif event is InputEventMouseMotion:
		_sample(event.position)
		if _dragging: accept_event()

func _sample(point: Vector2) -> void:
	var bounds: Dictionary = definition.maps[0].bounds
	var adjusted: Vector2 = point+input_offset
	var cell := Vector2i(floori(adjusted.x / cell_size), floori(adjusted.y / cell_size))
	if cell.x < 0 or cell.y < 0 or cell.x >= int(bounds.width) or cell.y >= int(bounds.depth):
		finish_stroke()
		_hover = Vector2i(-1, -1)
		queue_redraw()
		return
	_hover = cell
	hovered.emit(Vector3i(cell.x, cell.y, layer))
	queue_redraw()
	if not _dragging: return
	var start: Vector2i = cell if _last.x < 0 else _last
	for step: Vector2i in line_cells(start, cell):
		if _visited.has(step): continue
		_visited[step] = true
		painted.emit(Vector3i(step.x, step.y, layer), _erase)
	_last = cell

static func line_cells(start: Vector2i, finish: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var current: Vector2i = start
	var dx: int = absi(finish.x - start.x)
	var dy: int = -absi(finish.y - start.y)
	var sx: int = 1 if start.x < finish.x else -1
	var sy: int = 1 if start.y < finish.y else -1
	var error: int = dx + dy
	while true:
		cells.append(current)
		if current == finish: break
		var twice: int = error * 2
		if twice >= dy:
			error += dy
			current.x += sx
		if twice <= dx:
			error += dx
			current.y += sy
	return cells

static func draw_tool(target: CanvasItem, rect: Rect2, tool: String, direction: String = "R") -> void:
	# 总览只保留轮廓；固定像素内缩在小格下会产生负尺寸。
	if minf(rect.size.x, rect.size.y) < 16.0:
		var center: Vector2 = rect.get_center()
		var radius: float = rect.size.x * 0.3
		if tool == "goal":
			target.draw_circle(center, rect.size.x * 0.43, Color("92df82"), false, 1.0)
		elif tool in ["actor", "strong_actor"]:
			target.draw_circle(center, radius, Color("62d9d3"))
		elif tool != "air":
			var box: bool = tool.contains("box")
			target.draw_rect(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), Color("e8b65e") if box else Color("8297a6"))
			if box: target.draw_line(center - Vector2.ONE * radius, center + Vector2.ONE * radius, Color("243b49"), 1.0)
		return
	if tool in ["heavy_box", "strong_actor"]:
		draw_tool(target, rect, "box" if tool == "heavy_box" else "actor", direction)
		draw_weight_marker(target, rect, tool == "strong_actor")
		return
	if tool == "ladder":
		target.draw_rect(rect.grow(-3), Color("54778e"))
		for x: float in [0.3, 0.7]: target.draw_line(rect.position + rect.size * Vector2(x, 0.15), rect.position + rect.size * Vector2(x, 0.85), Color("ffe89b"), 2)
		for y: float in [0.3, 0.5, 0.7]: target.draw_line(rect.position + rect.size * Vector2(0.3, y), rect.position + rect.size * Vector2(0.7, y), Color("ffe89b"), 2)
		target.draw_string(ThemeDB.fallback_font, rect.position + Vector2(2, 12), direction, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
		return
	if tool.begins_with("station_"):
		target.draw_rect(rect.grow(-3), Color("ffd273"), false, 2.0)
		target.draw_string(ThemeDB.fallback_font, rect.position + Vector2(7,20), {"station_spring":"↗","station_glue":"∞","station_magnet":"±","station_wall_bomb":"※","station_power_push":"↑"}[tool], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("ffd273"))
		return
	var colors: Dictionary = {"air": Color("42515e"), "stone": Color("8297a6"), "wall": Color("54778e"), "breakable": Color("cb9867"), "actor": Color("62d9d3"), "box": Color("e8b65e"), "goal": Color("92df82"), "rock": Color("aa9bc1"), "jet": Color("f08068"), "spring": Color("d9ef80"), "ice": Color("a0e4ff"), "portal": Color("ce9dff"), "glue": Color("79e89a"), "lava": Color("ff7848"), "water_box": Color("80dfff"), "frost": Color("c8efff"), "fire_box": Color("ff9950"), "ice_box": Color("9cecff"), "pond": Color("54a6e8"), "glacier": Color("9cecff")}
	var color: Color = colors.get(tool, Color.WHITE)
	var center: Vector2 = rect.get_center()
	var radius: float = rect.size.x * 0.32
	if tool in ["power_charge", "wall_bomb"]:
		target.draw_circle(center, radius, Color("f0d174"), false, 2.0)
		target.draw_string(ThemeDB.fallback_font, center + Vector2(-6, 6), "+" if tool == "power_charge" else "B", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
	elif tool == "metal_box":
		target.draw_rect(rect.grow(-4), Color("b5ccd5"), false, 3.0)
		target.draw_line(center - Vector2(radius, radius), center + Vector2(radius, radius), Color.WHITE, 3.0)
	elif tool in ["magnet_attract", "magnet_repel"]:
		var axis: Vector2 = {"R": Vector2.RIGHT, "D": Vector2.DOWN, "L": Vector2.LEFT, "U": Vector2.UP}[direction]
		target.draw_circle(center, radius, Color("ef8ab9"), false, 3.0)
		target.draw_line(center - axis * radius, center + axis * radius, Color.WHITE, 2.0)
		target.draw_string(ThemeDB.fallback_font, center + Vector2(-5, 5), "+" if tool == "magnet_repel" else "−", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	elif tool in ["ice_box", "glacier"]:
		target.draw_rect(rect.grow(-4), color, false, 2.0)
		for offset: Vector2 in [Vector2(1,0),Vector2(0.5,0.86),Vector2(-0.5,0.86)]:
			target.draw_line(center - offset * radius, center + offset * radius, color, 2.0)
	elif tool == "pond":
		target.draw_rect(rect.grow(-3), Color("224e72"))
		for dy: float in [-0.5,0.5]: target.draw_line(center + Vector2(-radius,dy*radius), center + Vector2(radius,dy*radius), color, 2.0)
	elif tool == "fire_box":
		target.draw_rect(rect.grow(-4), color, false, 2.0)
		target.draw_colored_polygon(PackedVector2Array([center + Vector2(-radius * 0.6, radius), center + Vector2(-radius, 0), center + Vector2(0, -radius), center + Vector2(radius * 0.2, 0), center + Vector2(radius * 0.7, -radius * 0.5), center + Vector2(radius, radius)]), color)
	elif tool == "frost":
		target.draw_rect(rect.grow(-3), Color("386c86"))
		target.draw_polyline(PackedVector2Array([rect.position + Vector2(4, 4), center + Vector2(0, -radius), rect.end - Vector2(4, 4), center + Vector2(-radius, 0), rect.position + Vector2(4, 4)]), color, 2.0)
	elif tool == "water_box":
		target.draw_rect(rect.grow(-4), color, false, 2.0)
		var drop := PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius * 0.7, radius * 0.3), center + Vector2(radius * 0.4, radius), center + Vector2(-radius * 0.4, radius), center + Vector2(-radius * 0.7, radius * 0.3)])
		target.draw_colored_polygon(drop, color)
	elif tool == "lava":
		target.draw_rect(rect.grow(-3), Color("672d28"))
		for offset: float in [-0.5, 0.5]:
			var points := PackedVector2Array()
			for i: int in range(5): points.append(center + Vector2((float(i) / 2.0 - 1.0) * radius, offset * radius + (0.2 if i % 2 else -0.2) * radius))
			target.draw_polyline(points, color, 2.0)
	elif tool in ["actor", "goal"]:
		target.draw_circle(center, radius if tool == "actor" else rect.size.x * 0.44, color, tool == "actor", -1.0 if tool == "actor" else 2.0)
		if tool == "actor": target.draw_circle(center - Vector2(0, radius * 0.4), radius * 0.3, Color("173442"))
		else:
			# 靶心与四向刻度区别于传送格双环，也不依赖颜色辨认。
			target.draw_circle(center, radius * 0.3, color)
			for axis: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				target.draw_line(center + axis * radius * 0.7, center + axis * radius * 1.35, color, 2.0)
	elif tool == "glue":
		var axis: Vector2 = {"R": Vector2.RIGHT, "D": Vector2.DOWN, "L": Vector2.LEFT, "U": Vector2.UP}[direction]
		target.draw_line(center - axis * radius, center + axis * radius, color, 4.0)
		for sign_value: float in [-1.0, 1.0]:
			target.draw_circle(center + axis * radius * sign_value, radius * 0.5, color, false, 2.0)
	elif tool == "portal":
		target.draw_circle(center, radius * 1.2, color, false, 2.0)
		target.draw_circle(center, radius * 0.75, color, false, 2.0)
	elif tool == "ice":
		target.draw_rect(rect.grow(-3), Color("386c86"))
		for angle: float in [0.0, PI / 3.0, PI * 2.0 / 3.0]:
			var axis := Vector2(cos(angle), sin(angle)) * radius
			target.draw_line(center - axis, center + axis, color, 2.0)
			target.draw_line(center + axis * 0.5, center + axis * 0.6 + axis.rotated(PI / 2.0) * 0.25, color, 2.0)
	elif tool == "spring":
		var vector: Vector2 = {"R": Vector2.RIGHT, "D": Vector2.DOWN, "L": Vector2.LEFT, "U": Vector2.UP}[direction]
		var side := Vector2(-vector.y, vector.x)
		var points := PackedVector2Array()
		for index: int in range(9):
			points.append(center + vector * radius * (float(index) / 4.0 - 1.0) + side * radius * (0.55 if index % 2 else -0.55))
		target.draw_polyline(points, color, 2.0)
		var tip: Vector2 = center + vector * radius * 1.35
		target.draw_line(center, tip, Color.WHITE, 2.0)
		target.draw_line(tip, tip - vector * radius * 0.5 + side * radius * 0.4, Color.WHITE, 2.0)
		target.draw_line(tip, tip - vector * radius * 0.5 - side * radius * 0.4, Color.WHITE, 2.0)
	elif tool == "rock":
		target.draw_colored_polygon(PackedVector2Array([center + Vector2(-radius, 0), center + Vector2(-radius * 0.4, -radius), center + Vector2(radius * 0.7, -radius * 0.6), center + Vector2(radius, radius), center + Vector2(-radius * 0.6, radius)]), color)
	else:
		var box := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2)
		target.draw_rect(box, color, tool != "air", -1.0 if tool != "air" else 2.0)
		if tool in ["box", "breakable", "air"]:
			target.draw_line(box.position, box.end, Color("243b49"), 2.0)
			target.draw_line(Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), Color("243b49"), 2.0)
		if tool == "stone" or tool == "wall":
			target.draw_line(center - Vector2(radius, 0), center + Vector2(radius, 0), Color("b7c8cf"), 2.0)
		if tool == "jet":
			var vector: Vector2 = {"R": Vector2.RIGHT, "D": Vector2.DOWN, "L": Vector2.LEFT, "U": Vector2.UP}[direction]
			target.draw_line(center - vector * radius, center + vector * radius, Color.WHITE, 3.0)
			target.draw_circle(center + vector * radius, 3.0, Color.WHITE)

func _draw() -> void:
	if definition.is_empty(): return
	var bounds: Dictionary = definition.maps[0].bounds
	for y: int in range(int(bounds.depth)):
		for x: int in range(int(bounds.width)):
			var rect := Rect2(Vector2(x, y) * cell_size, Vector2.ONE * cell_size)
			draw_rect(rect.grow(-1), Color("263c49") if (x + y) % 2 == 0 else Color("2b424f"))
	for entity: Dictionary in definition.get("features", []):
		if entity.kind in ["ice", "portal"] and int(entity.position[2]) == layer: _draw_entity(entity, entity.kind)
	for voxel: Dictionary in definition.maps[0].voxels:
		if int(voxel.position[2]) == layer: _draw_entity(voxel, str(voxel.kind))
	for group: String in ["goals", "rocks", "boxes", "actors", "hazards", "features"]:
		for entity: Dictionary in definition.get(group, []):
			if int(entity.position[2]) == layer and not (group == "features" and entity.kind in ["ice", "portal"]):
				_draw_entity(entity, {"goals": "goal", "rocks": "rock", "boxes": "box", "actors": "actor", "hazards": "jet", "features": str(entity.get("kind", "spring"))}[group])
	# 最后覆盖绘制，避免箱子图案遮住同格目标的图形标签。
	for group: String in ["goals", "boxes"]:
		for entity: Dictionary in definition.get(group, []):
			if int(entity.position[2]) != layer: continue
			var rect := Rect2(Vector2(entity.position[0], entity.position[1]) * cell_size, Vector2.ONE * cell_size)
			draw_tag(self, rect, str(entity.get("tag", entity.get("accept_tag", "neutral"))), group == "goals")
	for ladder: Dictionary in definition.get("ladders", []):
		if int(ladder.position[2]) == layer: _draw_entity(ladder, "ladder")
	if _hover.x >= 0: draw_rect(Rect2(Vector2(_hover) * cell_size, Vector2.ONE * cell_size).grow(-1), Color("edf8cb"), false, 2.0)

	for pickup: Dictionary in definition.get("pickups", []):
		if int(pickup.position[2]) == layer: _draw_entity(pickup, pickup.item)

	for station: Dictionary in definition.get("stations", []):
		if int(station.position[2]) != layer: continue
		var rect := Rect2(Vector2(station.position[0],station.position[1])*cell_size, Vector2.ONE*cell_size)
		draw_tool(self, rect, "station_"+station.action)
		var end: Vector3i = load("res://scripts/core/station_rules.gd").target(definition,station)
		var target_rect := Rect2(Vector2(end.x,end.y)*cell_size, Vector2.ONE*cell_size)
		draw_rect(target_rect.grow(-2), Color("ffd273"), false, 2.0)
		draw_line(rect.get_center(),target_rect.get_center(),Color("ffd273"),2.0)

func _draw_entity(entity: Dictionary, tool: String) -> void:
	if tool == "magnet": tool = "magnet_" + str(entity.mode)
	if tool == "box" and entity.get("material") == "metal": tool = "metal_box"
	if tool == "box" and entity.get("element", "none") in ["water", "fire", "ice"]: tool = entity.element + "_box"
	draw_tool(self, Rect2(Vector2(entity.position[0], entity.position[1]) * cell_size, Vector2.ONE * cell_size), tool, str(entity.get("direction", "R")))

	if entity.get("weight", 1) == 2 or entity.get("base_strength", 1) == 2:
		draw_weight_marker(self, Rect2(Vector2(entity.position[0], entity.position[1]) * cell_size, Vector2.ONE * cell_size), entity.has("base_strength"))
	if tool == "portal" and cell_size >= 16.0:
		var label: String = str(entity.pair_id).trim_prefix("pair_").left(4)
		var origin := Vector2(entity.position[0], entity.position[1]) * cell_size
		draw_string(ThemeDB.fallback_font, origin + Vector2(3, cell_size - 3), label, HORIZONTAL_ALIGNMENT_LEFT, cell_size - 6, 10, Color("ead7ff"))

# 上沿左右分区使共格箱/目标徽记并存，中央保留元素与材质图案。
static func draw_tag(target: CanvasItem, rect: Rect2, tag: String, goal: bool = false) -> void:
	if tag == "neutral": return
	var radius: float = rect.size.x * 0.13
	var center: Vector2 = rect.position + Vector2(rect.size.x * (0.21 if goal else 0.79), rect.size.y * 0.2)
	target.draw_circle(center, radius + 2.0, Color("111d26"))
	var color: Color = Color("eff9dd")
	if tag == "circle": target.draw_circle(center, radius, color, false, 1.5)
	elif tag == "square": target.draw_rect(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), color, false, 1.5)
	elif tag == "triangle":
		target.draw_polyline(PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, radius), center + Vector2(-radius, radius), center + Vector2(0, -radius)]), color, 1.5)

# 下沿独立徽记，不与上沿箱/目标标签重叠。
static func draw_weight_marker(target: CanvasItem, rect: Rect2, actor: bool) -> void:
	if rect.size.x < 16.0: return
	var badge := Rect2(rect.position + Vector2(3, rect.size.y * 0.57), Vector2(rect.size.x * 0.65, rect.size.y * 0.4))
	target.draw_rect(badge, Color("111d26"))
	if not actor:
		for dy: float in [0.18, 0.32]:
			target.draw_line(badge.position + Vector2(2, badge.size.y * dy), badge.position + Vector2(8, badge.size.y * dy), Color.WHITE, 1.0)
	target.draw_string(ThemeDB.fallback_font, badge.position + Vector2(2 if actor else 10, badge.size.y - 1), "力2" if actor else "2", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(rect.size.y * 0.28)), Color.WHITE)
