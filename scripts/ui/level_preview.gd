extends Control
## 仅投影静态定义，不创建3D场景，也不从显示状态推导玩法。
var level_id: String = ""
var _bounds := Vector2i.ONE
var _floors: Dictionary = {}
var _walls: Dictionary = {}
var _goals: Dictionary = {}
var _boxes: Dictionary = {}
var _actors: Dictionary = {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(160,116)
	resized.connect(queue_redraw)

func show_definition(definition: Dictionary) -> void:
	level_id = str(definition.get("id",""))
	_floors.clear()
	_walls.clear()
	_goals.clear()
	_boxes.clear()
	_actors.clear()
	var map: Dictionary = definition.maps[0]
	_bounds = Vector2i(int(map.bounds.width),int(map.bounds.depth))
	for voxel: Dictionary in map.voxels:
		var p: Array = voxel.position
		var cell := Vector2i(int(p[0]),int(p[1]))
		if int(p[2]) == -1: _floors[cell] = true
		elif int(p[2]) == 0: _walls[cell] = true
	for entry: Dictionary in definition.goals: _goals[_cell(entry.position)] = true
	for entry: Dictionary in definition.boxes: _boxes[_cell(entry.position)] = true
	for entry: Dictionary in definition.actors: _actors[_cell(entry.position)] = true
	queue_redraw()

func _cell(position: Array) -> Vector2i:
	return Vector2i(int(position[0]),int(position[1]))

func _draw() -> void:
	if level_id.is_empty(): return
	var tile: float = minf((size.x-12.0)/_bounds.x,(size.y-12.0)/_bounds.y)
	if tile <= 0: return
	var origin: Vector2 = (size-Vector2(_bounds)*tile)*0.5
	for cell: Vector2i in _floors:
		var rect := Rect2(origin+Vector2(cell)*tile,Vector2.ONE*tile)
		if _walls.has(cell):
			draw_rect(rect.grow(-0.6),Color("597078"))
			continue
		draw_rect(rect.grow(-0.4),Color("253f48"))
		if _goals.has(cell):
			draw_rect(rect.grow(-tile*0.19),Color("83ddc2"),false,maxf(1.2,tile*0.08))
		if _boxes.has(cell):
			draw_rect(rect.grow(-tile*0.15),Color("e9b969"))
			draw_line(rect.position+Vector2.ONE*tile*0.28,rect.end-Vector2.ONE*tile*0.28,Color("68472d"),maxf(1.0,tile*0.06))
			draw_line(rect.position+Vector2(tile*0.72,tile*0.28),rect.position+Vector2(tile*0.28,tile*0.72),Color("68472d"),maxf(1.0,tile*0.06))
			if _goals.has(cell): draw_rect(rect.grow(-tile*0.12),Color("83ddc2"),false,maxf(1.0,tile*0.06))
		if _actors.has(cell):
			draw_circle(rect.get_center(),tile*0.3,Color("71c7e1"))
			draw_circle(rect.get_center()-Vector2(0,tile*0.08),tile*0.09,Color("f0f8f9"))
