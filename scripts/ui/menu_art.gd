extends Control
## 菜单原生矢量插画；不加载关卡、不抢占操作输入。
var reduce_motion: bool = false:
	set(value):
		reduce_motion=value
		set_process(not value)
		queue_redraw()
var _time: float = 0.0
func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_process(not reduce_motion)
	resized.connect(queue_redraw)
func _process(delta: float) -> void:
	_time+=delta
	queue_redraw()
func _draw() -> void:
	var unit: float = minf(size.x/500.0,size.y/440.0)
	var center: Vector2 = size*Vector2(0.49,0.40)
	var east := Vector2(48,18)*unit
	var south := Vector2(-18,42)*unit
	for y: int in range(5):
		for x: int in range(6):
			var at: Vector2 = center+east*(x-2.5)+south*(y-2)
			var drop := Vector2(0,14)*unit
			if y == 4:
				draw_colored_polygon(PackedVector2Array([at+south*0.95,at+east*0.95+south*0.95,at+east*0.95+south*0.95+drop,at+south*0.95+drop]),Color("365463"))
			if x == 5:
				draw_colored_polygon(PackedVector2Array([at+east*0.95,at+east*0.95+south*0.95,at+east*0.95+south*0.95+drop,at+east*0.95+drop]),Color("29434f"))
			draw_colored_polygon(PackedVector2Array([at,at+east*0.95,at+east*0.95+south*0.95,at+south*0.95]),Color("688581") if (x+y)%2==0 else Color("728c86"))
	for cell: Vector2i in [Vector2i(4,1),Vector2i(3,3)]:
		var at: Vector2 = center+east*(cell.x-2.5)+south*(cell.y-2)+Vector2(0,1)*unit
		var shape := PackedVector2Array([at+east*0.18+south*0.18,at+east*0.77+south*0.18,at+east*0.77+south*0.77,at+east*0.18+south*0.77])
		draw_colored_polygon(shape,Color("214c45"))
		shape.append(shape[0])
		var pulse: float = 1.0 if reduce_motion else 0.88+sin(_time*1.4)*0.12
		draw_polyline(shape,Color(0.51,0.86,0.77,pulse),3*unit,true)
		var middle: Vector2 = at+(east+south)*0.475
		draw_colored_polygon(PackedVector2Array([middle-east*0.11,middle-south*0.11,middle+east*0.11,middle+south*0.11]),Color("a7f0d5"))
	for cell: Vector2i in [Vector2i(1,1),Vector2i(2,2),Vector2i(3,2),Vector2i(2,4)]:
		var base: Vector2 = center+east*(cell.x-2.5)+south*(cell.y-2)
		draw_colored_polygon(PackedVector2Array([base+east*0.12+south*0.12,base+east*1.02+south*0.12,base+east*1.02+south*1.02,base+east*0.12+south*1.02]),Color(0.04,0.09,0.11,0.22))
		if cell == Vector2i(2,2):
			var feet: Vector2 = base+(east+south)*0.5
			_cube(feet-east*0.20-south*0.20,east*0.40,south*0.40,Vector2(0,24)*unit,Color("65c3c8"),Color("3b899c"),Color("347580"))
			var head: Vector2 = feet-Vector2(0,25)*unit
			_cube(head-east*0.16-south*0.16,east*0.32,south*0.32,Vector2(0,12)*unit,Color("ffe0aa"),Color("edbd88"),Color("ce9f74"))
			_cube(head-east*0.23-south*0.23-Vector2(0,12)*unit,east*0.46,south*0.46,Vector2(0,5)*unit,Color("ffe181"),Color("e8b14d"),Color("cb9438"))
			continue
		var top: Vector2 = base-Vector2(0,32)*unit
		_cube(base,east*0.9,south*0.9,Vector2(0,32)*unit,Color("e4b66c"),Color("a7783c"),Color("785333"))
		var lid := PackedVector2Array([top+(east+south)*0.10,top+east*0.80+south*0.10,top+(east+south)*0.80,top+east*0.10+south*0.80,top+(east+south)*0.10])
		draw_polyline(lid,Color("f9dfac"),2.2*unit,true)
		draw_line(top+east*0.45+south*0.10,top+east*0.45+south*0.80,Color("f9dfac"),2.2*unit,true)

func _cube(base: Vector2, east: Vector2, south: Vector2, lift: Vector2, top_color: Color, front_color: Color, side_color: Color) -> void:
	var top: Vector2 = base-lift
	draw_colored_polygon(PackedVector2Array([top+south,top+east+south,base+east+south,base+south]),front_color)
	draw_colored_polygon(PackedVector2Array([top+east,top+east+south,base+east+south,base+east]),side_color)
	draw_colored_polygon(PackedVector2Array([top,top+east,top+east+south,top+south]),top_color)
