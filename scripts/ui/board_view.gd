extends Control
## 只读投影：不从画面推导规则，也不写入会话状态。

const FLOOR: Color = Color("293540")
const WALL: Color = Color("53616b")
const GOLD: Color = Color("efba62")
const MINT: Color = Color("79dbc5")

var _definition: Dictionary = {}
var _state: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func display(definition: Dictionary, state: Dictionary) -> void:
	_definition = definition
	_state = state
	queue_redraw()

func _draw() -> void:
	var root_id: String = str(_definition.get("root_map_id", ""))
	var map: Dictionary = {}
	for entry: Dictionary in _definition.get("maps", []):
		if str(entry.get("id", "")) == root_id:
			map = entry
			break
	if map.is_empty():
		return
	var width: int = int(map.get("width", 0))
	var height: int = int(map.get("height", 0))
	if width <= 0 or height <= 0:
		return
	var cell: float = minf((size.x - 32.0) / width, (size.y - 32.0) / height)
	if cell <= 0.0:
		return
	var origin: Vector2 = (size - Vector2(width, height) * cell) * 0.5
	var terrain: Array = map.get("terrain", [])
	for y: int in range(height):
		var row: String = str(terrain[y])
		for x: int in range(width):
			var tile: Rect2 = Rect2(origin + Vector2(x, y) * cell, Vector2.ONE * cell).grow(-1.5)
			var wall: bool = row.substr(x, 1) == "#"
			draw_style_box(_tile_style(WALL if wall else FLOOR), tile)
			if wall:
				draw_line(tile.position + Vector2(4, 5), Vector2(tile.end.x - 4, tile.position.y + 5), Color("72808a"), 2.0)
			else:
				draw_circle(tile.position + Vector2.ONE * 6.0, 1.2, Color("41505a"))
	var goal_cells: Array[Vector2i] = []
	for goal: Dictionary in _definition.get("goals", []):
		if str(goal.get("map_id", "")) != root_id:
			continue
		var position_data: Array = goal.get("position", [0, 0])
		var coordinate: Vector2i = Vector2i(int(position_data[0]), int(position_data[1]))
		goal_cells.append(coordinate)
		var center: Vector2 = origin + (Vector2(coordinate) + Vector2.ONE * 0.5) * cell
		draw_rect(Rect2(center - Vector2.ONE * cell * 0.3, Vector2.ONE * cell * 0.6), MINT, false, 2.0)
		draw_circle(center, cell * 0.075, MINT)
	var boxes: Dictionary = _state.get("boxes", {})
	for box_id: String in boxes:
		var coordinate: Vector2i = boxes[box_id]
		var tile: Rect2 = Rect2(origin + Vector2(coordinate) * cell, Vector2.ONE * cell).grow(-cell * 0.15)
		var on_goal: bool = coordinate in goal_cells
		var ink: Color = MINT if on_goal else GOLD
		draw_style_box(_tile_style(ink), tile)
		draw_rect(tile.grow(-cell * 0.08), Color("4b4538"), false, 2.0)
		if on_goal:
			var start: Vector2 = tile.position + tile.size * Vector2(0.22, 0.5)
			var middle: Vector2 = tile.position + tile.size * Vector2(0.43, 0.72)
			var end: Vector2 = tile.position + tile.size * Vector2(0.8, 0.28)
			draw_line(start, middle, Color("213a35"), 3.0, true)
			draw_line(middle, end, Color("213a35"), 3.0, true)
		else:
			draw_line(tile.position + tile.size * 0.2, tile.position + tile.size * 0.8, Color("665132"), 2.0, true)
			draw_line(tile.position + tile.size * Vector2(0.8, 0.2), tile.position + tile.size * Vector2(0.2, 0.8), Color("665132"), 2.0, true)
	var actors: Dictionary = _state.get("actors", {})
	for actor_id: String in actors:
		var coordinate: Vector2i = actors[actor_id]
		var center: Vector2 = origin + (Vector2(coordinate) + Vector2.ONE * 0.5) * cell
		draw_circle(center + Vector2(0, cell * 0.08), cell * 0.29, Color("101d26"))
		draw_circle(center, cell * 0.28, Color("e7edf0"))
		draw_arc(center, cell * 0.29, PI, TAU, 20, GOLD, cell * 0.09, true)
		draw_circle(center + Vector2(-0.09, 0.02) * cell, cell * 0.035, Color("26343f"))
		draw_circle(center + Vector2(0.09, 0.02) * cell, cell * 0.035, Color("26343f"))

func _tile_style(color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	return style
