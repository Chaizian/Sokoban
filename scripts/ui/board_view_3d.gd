extends Control
## 只读 schema3 视图；显示对象绝不回写定义/状态。方向名为 U/D/L/R。
signal camera_changed
signal inspected(details: Dictionary)
signal direction_previewed(direction: String)
const DISPLAY_FONT = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
const TERRAIN_SHADER = preload("res://assets/shaders/board_terrain.gdshader")
const AssetFactory = preload("res://scripts/ui/voxel_asset_factory.gd")
const GoalRules = preload("res://scripts/core/goal_rules.gd")
const TAG_LABELS: Dictionary = {"circle": "○ 圆", "triangle": "△ 三角", "square": "□ 方"}
const TAG_COLORS: Dictionary = {"circle": Color("ffcb75"), "triangle": Color("8ed8ff"), "square": Color("e6b3ff")}
const TERRAIN_INFO: Dictionary = {
	6:{"title":"岩浆", "body":"不能直接踏入；水箱接触后会冷却成石块。"},
	7:{"title":"冰障", "body":"阻挡通行并支撑上方物体；火箱接触后会融化。"},
	8:{"title":"水域", "body":"不能直接踏入；冰箱接触后会冻成可滑行的冰面。"},
	9:{"title":"冻面", "body":"可以通行，进入后沿原方向滑行；火箱接触会融回危险水域。"}
}

var camera_quadrant: int = 0
var camera_preset: String = "gameplay"
const CAMERA_PRESETS: Array[String] = ["classic", "gameplay", "near_top"]
var top_view: bool = false
const Space = preload("res://scripts/core/cell_space.gd")
var cutaway_walls: bool = true
var _last_definition: Dictionary = {}
var _last_state: Dictionary = {}
var _move_preview: Node3D
var _hover_direction: String = ""
var _render_density := Vector2.ONE
var _frame_points: Array[Vector3] = []
var _viewport: SubViewport
var _world: Node3D
var _camera: Camera3D
var _grid: GridMap
var _cells: Dictionary = {}
var _entities: Dictionary = {}
var _meshes: Dictionary = {}
var _assets := AssetFactory.new()
var _materials: Dictionary = {}
var _terrain_materials: Dictionary = {}
var _break_preview: Node3D
var _spring_display: Node3D
var _hazard_display: Node3D
var _wall_edges: Node3D
var _wall_footprints: Dictionary = {}
var _guidance_marker: Node3D
var _guidance_cell: Variant = null
var _context_marker: Node3D
var _context_cell: Variant = null

func face_actor(actor_id: String, direction: String) -> void:
	var key: String = "actors:" + actor_id
	if _entities.has(key): _entities[key].rotation_degrees.y = {"U": 0, "R": -90, "D": 180, "L": 90}[direction]

func show_context_target(cell: Variant) -> void:
	if cell == _context_cell: return
	_context_cell = cell
	if is_instance_valid(_context_marker):
		_world.remove_child(_context_marker)
		_context_marker.queue_free()
		_context_marker = null
	if not cell is Vector3i: return
	_context_marker = Node3D.new()
	_world.add_child(_context_marker)
	var center := Vector3(cell.x + 0.5, cell.z + 0.08, cell.y + 0.5)
	for offset: float in [-0.49, 0.49]:
		_part(_context_marker, "context_x", Vector3(1.02, 0.05, 0.045), center + Vector3(0, 0, offset), Color("ffd273"))
		_part(_context_marker, "context_z", Vector3(0.045, 0.05, 1.02), center + Vector3(offset, 0, 0), Color("ffd273"))

func show_hazard_state(definition: Dictionary, state: Dictionary) -> void:
	if is_instance_valid(_hazard_display):
		_world.remove_child(_hazard_display)
		_hazard_display.queue_free()
		_hazard_display = null
	if not definition.get("required_features", []).has("hazard_jets"):
		return
	var field = load("res://scripts/core/hazard_field.gd")
	_hazard_display = Node3D.new()
	_world.add_child(_hazard_display)
	for cell: Vector3i in field.cells(definition, state, state.active_map_id):
		var center := Vector3(cell.x + 0.5, cell.z + 0.18, cell.y + 0.5)
		_part(_hazard_display, "heat_x", Vector3(0.86, 0.10, 0.15), center, Color("ff6844"))
		_part(_hazard_display, "heat_z", Vector3(0.15, 0.10, 0.86), center, Color("ff6844"))
	for jet: Dictionary in definition.hazards:
		if jet.map_id != state.active_map_id:
			continue
		var nozzle := Node3D.new()
		_hazard_display.add_child(nozzle)
		nozzle.position = _world_position(_cell(jet.position))
		nozzle.rotation_degrees.y = {"R": 0, "D": -90, "L": 180, "U": 90}[jet.direction]
		_part(nozzle, "nozzle", Vector3(0.22, 0.40, 0.58), Vector3(0.54, 0, 0), Color("303b48"))
		_part(nozzle, "nozzle_arrow", Vector3(0.65, 0.09, 0.12), Vector3(0.56, 0.35, 0), Color("ffd273"))
		for offset: float in [-0.12, 0.12]:
			var tip := _part(nozzle, "nozzle_tip", Vector3(0.30, 0.09, 0.10), Vector3(0.75, 0.35, offset), Color("ffd273"))
			tip.rotation_degrees.y = 45 if offset < 0 else -45
var _bounds: Dictionary = {"width": 1, "depth": 1, "min_h": -1, "height": 3}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseMotion: _inspect_at(event.position))
	mouse_exited.connect(func() -> void:
		inspected.emit({})
		_hover_direction = ""
		direction_previewed.emit(""))
	# 画面作为完整棋盘面板，不再用与UI割裂的纯色矩形填满背景。
	var stage := Panel.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stage_style := StyleBoxFlat.new()
	stage_style.bg_color = Color("182a34")
	stage_style.border_color = Color("304a55")
	stage_style.set_border_width_all(1)
	stage_style.set_corner_radius_all(12)
	stage.add_theme_stylebox_override("panel",stage_style)
	add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var surface := TextureRect.new()
	surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.stretch_mode = TextureRect.STRETCH_SCALE
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)
	surface.texture = _viewport.get_texture()
	get_window().size_changed.connect(func() -> void: _sync_render_size.call_deferred())
	_world = Node3D.new()
	_viewport.add_child(_world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("182733")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("bdd5e2")
	settings.ambient_light_energy = 0.46
	settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = settings
	_world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.light_color = Color("fff0d5")
	light.light_energy = 1.10
	light.shadow_enabled = true
	# 正交镜头距棋盘约40单位；保留级联覆盖并缩短远景范围，集中阴影精度。
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_max_distance = 60.0
	light.shadow_blur = 1.0
	_world.add_child(light)
	# 无阴影冷补光只抬起背光面；不新增阴影贴图或逐帧重建。
	var fill := DirectionalLight3D.new()
	fill.name = "BoardFillLight"
	fill.rotation_degrees = Vector3(-32, 145, 0)
	fill.light_color = Color("b7d5ed")
	fill.light_energy = 0.22
	fill.shadow_enabled = false
	_world.add_child(fill)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.current = true
	_world.add_child(_camera)
	_grid = GridMap.new()
	_grid.cell_size = Vector3.ONE
	var library := MeshLibrary.new()
	# 简化模式仅保留墙脚的禁行占地与边线；可站立台地仍显示真实高度。
	for i in range(10):
		library.create_item(i)
		var dimensions := Vector3(0.97, 0.98, 0.97)
		var offset := Vector3.ZERO
		var color := Color("71858c")
		if i == 3: color = Color("a6b9ba")
		if i == 8: color = Color("276eaa")
		if i == 9: color = Color("7ce1f3")
		if i == 7:
			color = Color("b7eaff")
			dimensions = Vector3(0.86, 0.98, 0.86)
		if i == 6:
			color = Color("ef5c28")
		if i == 5:
			color = Color("354b58")
			dimensions = Vector3(0.98, 0.12, 0.98)
			offset.y = -0.44
		if i == 4:
			color = Color("e5a152")
			dimensions = Vector3(0.72, 0.98, 0.72)
		if i in [1, 2]:
			dimensions.y = 0.28
			offset.y = -0.36
			color = Color("a9c0c6") if i == 1 else Color("bed1d0")
		var material: Material = _terrain_material(i) if i in [0,3,5] else _material("terrain%d" % i,color)
		library.set_item_mesh(i, _box_mesh("terrain%d" % i, dimensions, material))
		library.set_item_mesh_transform(i, Transform3D(Basis.IDENTITY, offset))
	_grid.mesh_library = library
	_world.add_child(_grid)
	resized.connect(_fit_camera)
	_fit_camera()

func _inspect_at(position: Vector2) -> void:
	if _last_definition.is_empty() or not is_instance_valid(_camera): return
	var best: Dictionary = {}
	var distance: float = 30.0
	for category: String in ["boxes","goals","actors","features","rocks","hazards","ladders"]:
		for entry: Dictionary in _last_definition.get(category,[]):
			if entry.map_id != _last_state.active_map_id: continue
			var cell: Vector3i = Space.from_array(entry.position)
			if category in ["boxes","actors","rocks"]:
				var placements: Dictionary = _last_state.get(category,{})
				if not placements.has(entry.id): continue
				cell = placements[entry.id]
			var point: Vector3 = _world_position(cell) + Vector3(0,0.15,0)
			var projected: Vector2 = _camera.unproject_position(point) * size / Vector2(_viewport.size)
			var gap: float = projected.distance_to(position)
			if gap >= distance: continue
			distance = gap
			best = _inspection(entry,category,cell)
	if best.is_empty():
		for grid_cell: Vector3i in _cells:
			if not TERRAIN_INFO.has(_cells[grid_cell]): continue
			var point := Vector3(grid_cell.x+0.5,grid_cell.y+1.03,grid_cell.z+0.5)
			var projected: Vector2 = _camera.unproject_position(point)*size/Vector2(_viewport.size)
			var gap: float = projected.distance_to(position)
			if gap >= minf(24.0,distance): continue
			distance = gap
			best = TERRAIN_INFO[_cells[grid_cell]].duplicate()
			best.cell = Vector3i(grid_cell.x,grid_cell.z,grid_cell.y+1)
			best.body = "高度 %d 层\n" % best.cell.z + best.body
	inspected.emit(best)
	if not _last_state.actors.has(_last_state.active_actor_id):
		_hover_direction = ""
		direction_previewed.emit("")
		return
	var hovered: String = ""
	var near: float = 23.0
	for direction: String in Space.DIRECTIONS:
		var cell: Vector3i = _last_state.actors[_last_state.active_actor_id] + Space.DIRECTIONS[direction]
		var projected: Vector2 = _camera.unproject_position(_world_position(cell))*size/Vector2(_viewport.size)
		var gap: float = projected.distance_to(position)
		if gap < near: near = gap; hovered = direction
	if hovered != _hover_direction:
		_hover_direction = hovered
		direction_previewed.emit(hovered)

func _inspection(entry: Dictionary, category: String, cell: Vector3i) -> Dictionary:
	var title: String = ""
	var body: String = ""
	var automatic: bool = _last_definition.required_features.has("automatic_mechanisms")
	var operation: String = "站在操作位按 E" if _last_definition.required_features.has("explicit_controls") else "在作用面旁按 E"
	if category == "features":
		match entry.kind:
			"spring": title = "弹簧面"; body = ("箱子进入箭头前的作用格，自动弹射" if automatic else operation+"预览弹射") + "\n距离 %d 格 · 承载 %d" % [entry.range,entry.capacity]
			"glue":
				title = {"bond":"胶合面","split":"拆胶面","anchor":"固定胶"}.get(entry.mode,"胶面")
				if _last_state.get("automatic_consumed",[]).has(entry.id): body = "这处胶面已用过，不能再次触发"
				elif automatic: body = "一次性：已粘合的组合占满双槽后自动拆开" if entry.mode == "split" else "一次性：两箱占满双槽后自动粘合"
				else: body = operation+"连接/释放"
			"magnet": title = "吸引磁体" if entry.mode == "attract" else "排斥磁体"; body = ("持续自动作用" if automatic else operation+"启动") + "\n同高金属箱 · 射程 %d 格\n非金属箱和地形会遮挡；目的格须空闲" % (int(entry.get("range",3)) if automatic else 3)
			"portal": title = "传送格"; body = "进入后到达配对传送格；出口被占用时不能通过"
			"ice": title = "冰面"; body = "沿进入方向滑行，遇阻停下"
	elif category == "boxes":
		title = {"water":"水箱","fire":"火箱","ice":"冰箱"}.get(entry.get("element","none"),"金属箱" if entry.get("material") == "metal" else "货箱")
		body = "%s · %s · 重量 %d\n图形标签：%s" % [{"water":"水元素","fire":"火元素","ice":"冰元素"}.get(entry.get("element","none"),"无元素"), "金属" if entry.get("material","wood") == "metal" else "木质", int(entry.get("weight",1)), TAG_LABELS.get(entry.get("tag","neutral"),"无图形标签")]
		body += _glue_inspection(str(entry.id))
		for goal: Dictionary in _last_definition.goals:
			if goal.map_id == entry.map_id and Space.from_array(goal.position) == cell:
				body += "\n" + _goal_inspection(goal)
	elif category == "goals": title = "目标位"; body = _goal_inspection(entry)
	elif category == "actors": title = "搬运员"; body = "方向移动 / 推箱 · Z 撤销"
	elif category == "rocks": title = "落石"; body = "不能直接推动；失去支撑后会下落。\n可以承重，也会占住通道。"
	elif category == "hazards": title = "喷口"; body = "沿箭头发出危险喷流 · 最远 %d 格\n同高度的箱子可挡住喷流。" % int(entry.range)
	elif category == "ladders": title = "梯子面"; body = "站在梯子这一侧，朝墙移动可攀登。\n入口侧：" + _screen_direction_label(str(entry.direction))
	if title.is_empty(): return {}
	body = "高度 %d 层\n" % cell.z + body
	if category in ["features","hazards"] and entry.has("direction"):
		body += "\n作用方向：" + _screen_direction_label(str(entry.direction))
	var footing := Vector3i(cell.x,cell.z-1,cell.y)
	if category in ["boxes","goals","actors"] and TERRAIN_INFO.has(_cells.get(footing,-1)):
		var ground: Dictionary = TERRAIN_INFO[_cells[footing]]
		body += "\n脚下是%s：%s" % [ground.title, {6:"危险；水箱可冷却",7:"阻挡；火箱可融化",8:"危险；冰箱可冻结",9:"滑行；火箱可融回水域"}[_cells[footing]]]
	return {} if title.is_empty() else {"title":title,"body":body,"cell":cell}

func _glue_inspection(box_id: String) -> String:
	# 只报告当前真实组合；不推断承载、推动资格或永久组合的寿命。
	for group: Dictionary in _last_state.get("glue_groups", {}).values():
		var members: Array = group.get("members", [])
		if not members.has(box_id): continue
		var weight: int = 0
		for box: Dictionary in _last_definition.boxes:
			if members.has(box.id): weight += int(box.get("weight", 1))
		var summary: String = "\n粘合组合：%d 箱 · 总重量 %d" % [members.size(), weight]
		if not str(group.get("anchor", "")).is_empty(): summary += " · 固定胶面"
		if group.has("turns_left"): summary += "\n剩余 %d 个有效动作回合" % int(group.turns_left)
		return summary
	return ""

func _goal_inspection(goal: Dictionary) -> String:
	var description: String = "目标要求：" + str(TAG_LABELS.get(goal.get("accept_tag","neutral"),"无图形标签"))
	for box: Dictionary in _last_definition.boxes:
		if box.map_id == goal.map_id and _last_state.boxes.get(box.id) == Space.from_array(goal.position):
			return description + (" · 已归位" if GoalRules.box_matches_goal(box,goal) else " · 标签不匹配，未归位")
	return description + " · 尚未归位"

func _screen_direction_label(world_direction: String) -> String:
	for screen: String in ["U","D","L","R"]:
		if screen_direction(screen) == world_direction:
			return {"U":"↑ 画面上方","D":"↓ 画面下方","L":"← 画面左方","R":"→ 画面右方"}[screen]
	return ""

func show_move_preview(report: Dictionary) -> void:
	if is_instance_valid(_move_preview):
		_world.remove_child(_move_preview)
		_move_preview.queue_free()
		_move_preview = null
	if report.is_empty(): return
	_move_preview = Node3D.new()
	_world.add_child(_move_preview)
	var ids: Dictionary = {}
	var tint := Color("a6f1db")
	for path: Dictionary in report.get("paths",[]):
		if path.map_id != _last_state.active_map_id: continue
		ids[path.id] = true
		var a: Vector3 = _world_position(path.from)+Vector3(0,-0.35,0)
		var b: Vector3 = _world_position(path.to)+Vector3(0,-0.35,0)
		if path.type == "entity_teleported":
			_preview_ring(a,tint)
			_preview_ring(b,tint)
			continue
		_preview_line(a,b,tint)
		var axis: Vector3 = (b-a).normalized()
		var side: Vector3 = axis.cross(Vector3.UP).normalized()
		if side.is_zero_approx(): side = Vector3.RIGHT
		_preview_line(b,b-axis*0.2+side*0.1,tint)
		_preview_line(b,b-axis*0.2-side*0.1,tint)
	for id: String in ids:
		for category: String in ["actors","boxes","rocks"]:
			if not report.final_state.get(category,{}).has(id): continue
			var center: Vector3 = _world_position(report.final_state[category][id])
			_preview_ring(center+Vector3(0,-0.38,0),tint)
			_preview_ring(center+Vector3(0,0.38,0),tint)
			for x: float in [-0.4,0.4]:
				for z: float in [-0.4,0.4]: _preview_line(center+Vector3(x,-0.38,z),center+Vector3(x,0.38,z),tint)
	if report.get("status") == "blocked" and report.command.get("type") == "move":
		var at: Vector3i = _last_state.actors[_last_state.active_actor_id]+Space.DIRECTIONS[report.command.direction]
		var center: Vector3 = _world_position(at)+Vector3(0,-0.32,0)
		_preview_line(center+Vector3(-0.3,0,-0.3),center+Vector3(0.3,0,0.3),Color("f6b29d"))
		_preview_line(center+Vector3(-0.3,0,0.3),center+Vector3(0.3,0,-0.3),Color("f6b29d"))

func _preview_ring(center: Vector3, color: Color) -> void:
	for offset: float in [-0.4,0.4]:
		_preview_line(center+Vector3(-0.4,0,offset),center+Vector3(0.4,0,offset),color)
		_preview_line(center+Vector3(offset,0,-0.4),center+Vector3(offset,0,0.4),color)

func _preview_line(a: Vector3, b: Vector3, color: Color) -> void:
	if a.is_equal_approx(b): return
	var line := _part(_move_preview,"prediction",Vector3(0.035,0.035,a.distance_to(b)),(a+b)/2,color)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.look_at(b,Vector3.RIGHT if absf((b-a).normalized().dot(Vector3.UP))>0.99 else Vector3.UP)

func set_guidance(cell: Variant) -> void:
	if cell == _guidance_cell: return
	_guidance_cell = cell
	if is_instance_valid(_guidance_marker):
		_world.remove_child(_guidance_marker)
		_guidance_marker.queue_free()
		_guidance_marker = null
	if cell == null: return
	_guidance_marker = Node3D.new()
	_world.add_child(_guidance_marker)
	var center: Vector3 = _world_position(cell) + Vector3(0,-0.43,0)
	for offset: float in [-0.46,0.46]:
		_part(_guidance_marker,"guide_x",Vector3(0.95,0.04,0.035),center+Vector3(0,0,offset),Color("ffe494"))
		_part(_guidance_marker,"guide_z",Vector3(0.035,0.04,0.95),center+Vector3(offset,0,0),Color("ffe494"))

func set_break_preview(cells: Array[Vector3i]) -> void:
	if is_instance_valid(_break_preview):
		_world.remove_child(_break_preview)
		_break_preview.queue_free()
		_break_preview = null
	if cells.is_empty():
		return
	_break_preview = Node3D.new()
	_world.add_child(_break_preview)
	for cell: Vector3i in cells:
		var center := Vector3(cell.x + 0.5, cell.z + 1.02, cell.y + 0.5)
		for offset: float in [-0.46, 0.46]:
			_part(_break_preview, "blast_edge_x", Vector3(0.98, 0.05, 0.07), center + Vector3(0, 0, offset), Color("ffe675"))
			_part(_break_preview, "blast_edge_z", Vector3(0.07, 0.05, 0.98), center + Vector3(offset, 0, 0), Color("ffe675"))

func _material(key: String, color: Color) -> StandardMaterial3D:
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		if color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 0.82
		_materials[key] = material
	return _materials[key]

func _terrain_material(kind: int) -> ShaderMaterial:
	if not _terrain_materials.has(kind):
		var material := ShaderMaterial.new()
		material.shader = TERRAIN_SHADER
		var top: Color = Color("9aafa6")
		var side: Color = Color("526b78")
		if kind == 3:
			top = Color("c2c9b9")
			side = Color("69808a")
		elif kind == 5:
			top = Color("344e5b")
			side = Color("273d4c")
		material.set_shader_parameter("top_tint",top)
		material.set_shader_parameter("side_tint",side)
		material.set_shader_parameter("panel_detail",1.0 if kind == 0 else 0.0)
		_terrain_materials[kind] = material
	return _terrain_materials[kind]

func _show_wall_edges(footprints: Dictionary) -> void:
	if footprints == _wall_footprints: return
	_wall_footprints = footprints.duplicate()
	if is_instance_valid(_wall_edges):
		_world.remove_child(_wall_edges)
		_wall_edges.queue_free()
		_wall_edges = null
	if footprints.is_empty(): return
	_wall_edges = Node3D.new()
	_world.add_child(_wall_edges)
	for cell: Vector3i in footprints:
		for direction: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i(0, -1, 0), Vector3i(0, 1, 0)]:
			if footprints.has(cell + direction): continue
			var center := Vector3(cell.x + 0.5 + direction.x * 0.49, cell.z + 0.14, cell.y + 0.5 + direction.y * 0.49)
			var dimensions := Vector3(0.045, 0.035, 1.0) if direction.x != 0 else Vector3(1.0, 0.035, 0.045)
			var edge := _part(_wall_edges, "boundary_x" if direction.x != 0 else "boundary_y", dimensions, center, Color("bdced3"))
			edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _box_mesh(key: String, dimensions: Vector3, material: Material) -> BoxMesh:
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = dimensions
		mesh.material = material
		_meshes[key] = mesh
	return _meshes[key]

func _part(parent: Node3D, key: String, dimensions: Vector3, offset: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = _box_mesh(key, dimensions, _material(key, color))
	part.position = offset
	parent.add_child(part)
	return part

func _style_box(entity: Node3D, entry: Dictionary) -> void:
	var signature: String = str(entry.get("material","wood"))+":"+str(entry.get("element","none"))+":"+str(entry.get("weight",1))
	if entity.get_meta("art_signature","") == signature: return
	var previous: Node = entity.get_node_or_null("Art")
	if previous != null: entity.remove_child(previous); previous.queue_free()
	entity.add_child(_assets.box_asset(entry))
	entity.set_meta("art_signature",signature)

func _make_entity(kind: String) -> Node3D:
	var node := Node3D.new()
	_world.add_child(node)
	if kind == "box":
		var badge := Node3D.new()
		badge.name = "Matched"
		node.add_child(badge)
		for offset: float in [-0.40,0.40]:
			_part(badge,"matched_x",Vector3(0.83,0.035,0.035),Vector3(0,0.44,offset),Color("8cf2cb"))
			_part(badge,"matched_z",Vector3(0.035,0.035,0.83),Vector3(offset,0.44,0),Color("8cf2cb"))
		var water := Label3D.new()
		water.font = DISPLAY_FONT
		water.name = "Water"
		water.text = "水"
		water.font_size = 48
		water.pixel_size = 0.009
		water.outline_size = 4
		water.modulate = Color("8feaff")
		water.position.y = 0.48
		water.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		water.visible = false
		node.add_child(water)
		var fire := Label3D.new()
		fire.font = DISPLAY_FONT
		fire.name = "Fire"
		fire.text = "火"
		fire.font_size = 48
		fire.pixel_size = 0.009
		fire.outline_size = 4
		fire.modulate = Color("ffb35c")
		fire.position.y = 0.48
		fire.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		fire.visible = false
		node.add_child(fire)
		var ice := Label3D.new()
		ice.font = DISPLAY_FONT
		ice.name = "Ice"
		ice.text = "冰"
		ice.font_size = 48
		ice.pixel_size = 0.009
		ice.outline_size = 4
		ice.modulate = Color("a0eeff")
		ice.position.y = 0.48
		ice.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ice.visible = false
		node.add_child(ice)
		var metal := Label3D.new()
		metal.font = DISPLAY_FONT
		metal.name = "Metal"
		metal.text = "金"
		metal.font_size = 48
		metal.pixel_size = 0.009
		metal.outline_size = 4
		metal.position.y = 0.48
		metal.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		metal.visible = false
		node.add_child(metal)
		var weight := Label3D.new()
		weight.font = DISPLAY_FONT
		weight.name = "Weight"
		weight.text = "2"
		weight.font_size = 48
		weight.pixel_size = 0.009
		weight.outline_size = 4
		weight.modulate = Color("e4eaf0")
		weight.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		weight.visible = false
		node.add_child(weight)
	elif kind == "rock":
		_part(node, "rock_body", Vector3(0.92, 0.92, 0.92), Vector3.ZERO, Color("758ba4"))
		for x: float in [-0.27, 0.27]:
			_part(node, "rock_ridge", Vector3(0.09, 0.07, 0.88), Vector3(x, 0.48, 0), Color("c5d6e7"))
	elif kind == "actor":
		_part(node, "coat", Vector3(0.36, 0.40, 0.27), Vector3(0, -0.04, 0), Color("59bfc9"))
		_part(node, "head", Vector3(0.29, 0.26, 0.29), Vector3(0, 0.29, 0), Color("ffd5a5"))
		_part(node, "hat", Vector3(0.39, 0.11, 0.38), Vector3(0, 0.47, 0), Color("f1c95a"))
		_part(node, "brim", Vector3(0.26, 0.06, 0.22), Vector3(0, 0.40, -0.24), Color("f1c95a"))
		_part(node,"Goggles",Vector3(0.28,0.10,0.045),Vector3(0,0.30,-0.145),Color("304c5a"))
		for x: float in [-0.07,0.07]: _part(node,"GoggleLens",Vector3(0.09,0.055,0.02),Vector3(x,0.30,-0.175),Color("aedce0"))
		_part(node,"Backpack",Vector3(0.27,0.29,0.13),Vector3(0,-0.01,0.19),Color("b77a43"))
		for x: float in [-0.10,0.10]: _part(node,"VestStrap",Vector3(0.055,0.27,0.025),Vector3(x,-0.04,-0.145),Color("f4bc64"))

		for x in [-0.12, 0.12]:
			_part(node, "boot", Vector3(0.16, 0.25, 0.24), Vector3(x, -0.36, 0), Color("263f51"))
			_part(node, "arm", Vector3(0.12, 0.33, 0.16), Vector3(x * 2, -0.02, 0), Color("59bfc9"))
		var strength := Label3D.new()
		strength.font = DISPLAY_FONT
		strength.name = "Strength"
		strength.text = "力2"
		strength.font_size = 44
		strength.position.y = 0.85
		strength.modulate = Color("ffda8c")
		strength.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		strength.visible = false
		node.add_child(strength)
	else:
		# 深色嵌板与亮色目标框形成明暗对照，浅地板上仍能一眼识别。
		var socket := _part(node,"goal_socket",Vector3(0.86,0.018,0.86),Vector3(0,-0.492,0),Color("244e47"))
		socket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for x in [-0.43, 0.43]:
			_part(node, "goal_side", Vector3(0.07, 0.035, 0.91), Vector3(x, -0.475, 0), Color("8cf2cb"))
		for z in [-0.43, 0.43]:
			_part(node, "goal_end", Vector3(0.80, 0.035, 0.07), Vector3(0, -0.475, z), Color("8cf2cb"))
		var diamond := _part(node, "goal_mark", Vector3(0.20, 0.025, 0.20), Vector3(0, -0.47, 0), Color("8cf2cb"))
		diamond.rotation.y = PI / 4
	if kind in ["box", "goal"]:
		var tag_badge := Label3D.new()
		tag_badge.font = DISPLAY_FONT
		tag_badge.name = "Tag"
		tag_badge.font_size = 48
		tag_badge.pixel_size = 0.005
		tag_badge.outline_size = 8
		tag_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag_badge.position.y = 0.76 if kind == "box" else -0.33
		tag_badge.visible = false
		node.add_child(tag_badge)
		if kind == "goal":
			var peer: Label3D = tag_badge.duplicate() as Label3D
			peer.name = "TagPeer"
			node.add_child(peer)
	return node

func _display_tag(entity: Node3D, tag: String, is_goal: bool) -> void:
	var badge: Label3D = entity.get_node("Tag") as Label3D
	badge.visible = TAG_LABELS.has(tag)
	badge.text = str(TAG_LABELS.get(tag, ""))
	badge.modulate = TAG_COLORS.get(tag, Color.WHITE)
	if is_goal:
		badge.text = str(TAG_LABELS.get(tag, "")).get_slice(" ", 0)
		badge.font_size = 56
		var peer: Label3D = entity.get_node("TagPeer") as Label3D
		peer.visible = badge.visible
		peer.text = badge.text
		peer.font_size = badge.font_size
		peer.modulate = badge.modulate
		for child: Node in entity.get_children():
			if child is MeshInstance3D:
				child.material_override = _material("goal_tag_" + tag, TAG_COLORS[tag]) if TAG_COLORS.has(tag) else null

func _cell(value: Variant) -> Vector3i:
	if value is Vector3i:
		return value
	return Vector3i(int(value[0]), int(value[1]), int(value[2]))

func _world_position(cell: Vector3i) -> Vector3:
	return Vector3(cell.x + 0.5, cell.z + 0.5, cell.y + 0.5)

func display(definition: Dictionary, state: Dictionary) -> void:
	_hover_direction = ""
	_last_definition = definition
	_last_state = state
	if not is_node_ready():
		return
	for child: Node in _world.get_children():
		if child.has_meta("power_pickup") or child.has_meta("wall_ladder") or child.has_meta("climb_hint") or child.has_meta("station"): child.queue_free()
	for station: Dictionary in definition.get("stations", []):
		var holder := Node3D.new()
		holder.set_meta("station", true)
		_world.add_child(holder)
		var p: Vector3i = Space.from_array(station.position)
		var active: bool = state.actors.get(state.active_actor_id) == p
		var tint: Color = {"spring":Color("efba62"),"glue":Color("79dbc5"),"magnet":Color("88cfee"),"wall_bomb":Color("ffb078"),"power_push":Color("cbb0ef")}[station.action]
		var center := Vector3(p.x+0.5,p.z+0.06,p.y+0.5)
		for offset: float in [-0.42,0.42]:
			_part(holder,"station_edge",Vector3(0.88,0.04,0.05),center+Vector3(0,0,offset),tint)
			_part(holder,"station_edge",Vector3(0.05,0.04,0.88),center+Vector3(offset,0,0),tint)
		var badge := Label3D.new()
		badge.font = DISPLAY_FONT
		badge.text = ("E " + {"spring":"弹射","glue":"粘胶","magnet":"磁力","wall_bomb":"引爆","power_push":"强化"}[station.action]) if active else {"spring":"↗","glue":"∞","magnet":"±","wall_bomb":"※","power_push":"↑"}[station.action]
		badge.modulate = tint
		badge.position = center + Vector3(0,0.25,0)
		badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		badge.font_size = 36
		holder.add_child(badge)
		var destination: Vector3i = load("res://scripts/core/station_rules.gd").target(definition,station)
		var end := Vector3(destination.x+0.5,destination.z+0.08,destination.y+0.5)
		if active and end != center:
			for offset: float in [-0.49,0.49]:
				_part(holder,"station_target",Vector3(1.0,0.04,0.04),end+Vector3(0,0,offset),Color("ffd273"))
				_part(holder,"station_target",Vector3(0.04,0.04,1.0),end+Vector3(offset,0,0),Color("ffd273"))
	for pickup: Dictionary in definition.get("pickups", []):
		if state.get("collected_pickups", []).has(pickup.id): continue
		var marker := Label3D.new()
		marker.font = DISPLAY_FONT
		marker.text = "强化 +%d" % pickup.amount if pickup.item == "power_charge" else "炸弹 +%d" % pickup.amount
		marker.position = _world_position(_cell(pickup.position)) + Vector3(0, 0.45, 0)
		marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		marker.font_size = 48
		marker.set_meta("power_pickup", true)
		_world.add_child(marker)
	for ladder: Dictionary in definition.get("ladders", []):
		var holder := Node3D.new()
		holder.name = "WallLadder_" + ladder.id
		holder.set_meta("wall_ladder", true)
		_world.add_child(holder)
		var dir: Vector3i = Space.DIRECTIONS[ladder.direction]
		var center: Vector3 = _world_position(_cell(ladder.position)) - Vector3(dir.x, 0, dir.y) * 0.52
		var side := Vector3(-dir.y, 0, dir.x)
		for offset: float in [-0.22, 0.22]:
			_part(holder, "rail", Vector3(0.05, 0.9, 0.05), center + side * offset, Color("ffe89b"))
		for h: float in [-0.3, -0.1, 0.1, 0.3]:
			_part(holder, "rung", Vector3(0.5 if dir.y != 0 else 0.05, 0.05, 0.5 if dir.x != 0 else 0.05), center + Vector3(0,h,0), Color("ffe89b"))
		var label := Label3D.new()
		label.font = DISPLAY_FONT
		label.text = "梯 ↑"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = center + Vector3(0,0.65,0)
		label.font_size = 40
		holder.add_child(label)
	if definition.required_features.has("contextual_climbing") and state.actors.has(state.active_actor_id) and not state.completed and not state.get("failed", false):
		# 四方向提示读取同一局面；复用本次display的查询，避免反复铺设相同体素索引。
		var climb_world: RefCounted = load("res://scripts/core/voxel_world.gd").new(definition, state)
		for direction: String in ["U", "D", "L", "R"]:
			var target: Vector3i = state.actors[state.active_actor_id] + Space.DIRECTIONS[direction]
			if climb_world.box_at(state.active_map_id, target).is_empty(): continue
			var trial: Dictionary = load("res://scripts/core/rule_engine.gd").apply_command(definition, state, {"type":"move", "direction":direction})
			if not trial.accepted or trial.state.actors[state.active_actor_id].z != target.z + 1: continue
			var hint := Label3D.new()
			hint.font = DISPLAY_FONT
			hint.text = "↑ 可登箱顶"
			hint.position = _world_position(target) + Vector3(0,0.8,0)
			hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			hint.font_size = 40
			hint.modulate = Color("ffe89b")
			hint.set_meta("climb_hint", true)
			_world.add_child(hint)
	var map_id: String = state.get("active_map_id", "")
	var desired: Dictionary = {}
	for map_data: Dictionary in definition.get("maps", []):
		if str(map_data.id) != map_id:
			continue
		_bounds = map_data.bounds
		for voxel: Dictionary in map_data.get("voxels", []):
			desired[_cell(voxel.position)] = str(voxel.kind)
	var overrides: Dictionary = state.get("cell_overrides", {}).get(map_id, {})
	for position: Variant in overrides:
		if str(overrides[position]) == "air":
			desired.erase(_cell(position))
		else:
			desired[_cell(position)] = str(overrides[position])
	var visible_cells: Dictionary = {}
	var wall_bases: Dictionary = {}
	var loaded_columns: Dictionary = {}
	for ladder: Dictionary in definition.get("ladders", []):
		var p: Vector3i = _cell(ladder.position)
		loaded_columns[Vector2i(p.x,p.y)] = p.z
	# 墙若实际承载箱/石块，保留其局部支撑柱，不能把承载物再次画成悬空。
	for group: String in ["boxes", "rocks"]:
		for entry: Dictionary in definition.get(group, []):
			if entry.map_id != map_id: continue
			var position: Vector3i = _cell(state.get(group, {}).get(entry.id, entry.position))
			if desired.get(position - Vector3i(0, 0, 1)) == "wall":
				var column := Vector2i(position.x, position.y)
				loaded_columns[column] = maxi(int(loaded_columns.get(column, -999)), position.z - 1)
	if cutaway_walls:
		for cell: Vector3i in desired:
			if desired[cell] != "wall": continue
			var column := Vector2i(cell.x, cell.y)
			if not wall_bases.has(column) or cell.z < wall_bases[column]: wall_bases[column] = cell.z
	var footprints: Dictionary = {}
	for cell: Vector3i in desired:
		var kind: String = desired[cell]
		if kind == "wall" and cutaway_walls:
			var column := Vector2i(cell.x, cell.y)
			if loaded_columns.has(column) and cell.z <= int(loaded_columns[column]):
				visible_cells[Vector3i(cell.x, cell.z, cell.y)] = 3
			elif cell.z == wall_bases[column]:
				visible_cells[Vector3i(cell.x, cell.z, cell.y)] = 5
			if cell.z == wall_bases[column]: footprints[cell] = true
			continue
		visible_cells[Vector3i(cell.x, cell.z, cell.y)] = 3 if kind == "wall" else 0
		if kind in ["pond", "glacier"]:
			visible_cells[Vector3i(cell.x, cell.z, cell.y)] = 8 if kind == "pond" else 9
		if kind == "frost":
			visible_cells[Vector3i(cell.x, cell.z, cell.y)] = 7
		if kind == "lava":
			visible_cells[Vector3i(cell.x, cell.z, cell.y)] = 6
		if kind == "breakable":
			visible_cells[Vector3i(cell.x, cell.z, cell.y)] = 4
	for cell: Vector3i in _cells:
		if not visible_cells.has(cell):
			_grid.set_cell_item(cell, GridMap.INVALID_CELL_ITEM)
	for cell: Vector3i in visible_cells:
		if _cells.get(cell, -1) != visible_cells[cell]:
			_grid.set_cell_item(cell, visible_cells[cell])
	_cells = visible_cells
	_show_wall_edges(footprints)
	var used: Dictionary = {}
	var goals: Dictionary = {}
	for goal: Dictionary in definition.get("goals", []):
		if str(goal.get("map_id", "")) == map_id:
			goals[_cell(goal.position)] = goal
	for group: String in ["goals", "rocks", "boxes", "actors"]:
		for entry: Dictionary in definition.get(group, []):
			if str(entry.get("map_id", "")) != map_id:
				continue
			var id: String = str(entry.id)
			var position: Vector3i = _cell(state.get(group, {}).get(id, entry.position))
			var key: String = group + ":" + id
			used[key] = true
			if not _entities.has(key):
				_entities[key] = _make_entity("rock" if group == "rocks" else ("box" if group == "boxes" else ("actor" if group == "actors" else "goal")))
			var entity: Node3D = _entities[key]
			entity.position = _world_position(position)
			if group == "boxes":
				_style_box(entity,entry)
				_display_tag(entity, str(entry.get("tag", "neutral")), false)
				entity.get_node("Water").visible = false
				entity.get_node("Fire").visible = false
				entity.get_node("Ice").visible = false
				entity.get_node("Metal").visible = false
				entity.get_node("Matched").visible = goals.has(position) and GoalRules.box_matches_goal(entry, goals[position])
				var has_element: bool = entry.get("element", "none") != "none"
				entity.get_node("Metal").position.y = 0.73 if has_element else 0.48
				entity.get_node("Tag").position.y = 1.0 if has_element and entry.get("material") == "metal" else 0.76
				entity.get_node("Weight").visible = int(entry.get("weight", 1)) == 2
				var has_tag: bool = entry.get("tag", "neutral") != "neutral"
				var has_material: bool = entry.get("material") == "metal"
				entity.get_node("Weight").position.y = 1.26 if has_tag and has_element and has_material else (1.02 if has_tag or (has_element and has_material) else (0.76 if has_element or has_material else 0.48))
			elif group == "goals":
				_display_tag(entity, str(entry.get("accept_tag", "neutral")), true)
			elif group == "actors":
				entity.get_node("Strength").visible = int(entry.get("base_strength", 1)) == 2
	for key: String in _entities.keys():
		if not used.has(key):
			_entities[key].queue_free()
			_entities.erase(key)
	show_hazard_state(definition, state)
	_show_springs(definition, state)
	_collect_frame_points()
	_fit_camera()

func rotate_camera(quarter_turns: int) -> void:
	camera_quadrant = posmod(camera_quadrant + quarter_turns, 4)
	_fit_camera()
	camera_changed.emit()

func set_cutaway_walls(enabled: bool) -> void:
	cutaway_walls = enabled
	if not _last_definition.is_empty():
		display(_last_definition, _last_state)
	camera_changed.emit()

func reset_camera() -> void:
	camera_quadrant = 0
	camera_preset = "gameplay"
	top_view = false
	_fit_camera()
	camera_changed.emit()

func set_camera_preset(preset: String) -> bool:
	if preset not in CAMERA_PRESETS:
		return false
	camera_preset = preset
	camera_quadrant = 0
	top_view = false
	_fit_camera()
	camera_changed.emit()
	return true

func set_top_view(enabled: bool) -> void:
	top_view = enabled
	_fit_camera()
	camera_changed.emit()

func _sync_render_size() -> void:
	if not is_instance_valid(_viewport) or not is_inside_tree(): return
	var logical: Vector2 = get_viewport().get_visible_rect().size
	if logical.x <= 0 or logical.y <= 0: return
	_render_density = Vector2(get_window().size) / logical
	var pixels := Vector2i(clampi(ceili(size.x*_render_density.x),2,8192),clampi(ceili(size.y*_render_density.y),2,8192))
	if _viewport.size != pixels: _viewport.size = pixels

func _collect_frame_points() -> void:
	_frame_points.clear()
	for cell: Vector3i in _cells:
		var item: int = _cells[cell]
		var mesh: Mesh = _grid.mesh_library.get_item_mesh(item)
		var transform: Transform3D = _grid.mesh_library.get_item_mesh_transform(item)
		var bounds: AABB = mesh.get_aabb()
		for corner: int in range(8):
			_frame_points.append(Vector3(cell)+Vector3.ONE*0.5+transform*bounds.get_endpoint(corner))
	for node: Node in _world.find_children("*","MeshInstance3D",true,false):
		var bounds: AABB = node.get_aabb()
		for corner: int in range(8): _frame_points.append(node.global_transform*bounds.get_endpoint(corner))

func _fit_camera() -> void:
	_sync_render_size()
	if not is_instance_valid(_camera):
		return
	var width: float = float(_bounds.get("width", 1))
	var depth: float = float(_bounds.get("depth", 1))
	var extent := AABB(Vector3.ZERO,Vector3(width,0.1,depth))
	if not _frame_points.is_empty():
		extent = AABB(_frame_points[0],Vector3.ZERO)
		for point: Vector3 in _frame_points: extent = extent.expand(point)
	var center: Vector3 = extent.get_center()
	var angle: float = camera_quadrant * PI / 2
	# 保留原斜视作对照；默认45°俯视、10°水平偏转，保留轻微斜向关系。
	var offset := Vector3(7, 12, 10).normalized()
	if camera_preset != "classic":
		var elevation: float = deg_to_rad(75.0 if camera_preset == "near_top" else 45.0)
		offset = Vector3(0, sin(elevation), cos(elevation)).rotated(Vector3.UP, deg_to_rad(10.0) if camera_preset == "gameplay" else 0.0)
	offset = offset.rotated(Vector3.UP, angle)
	var up := Vector3.UP
	if top_view:
		offset = Vector3(0, 20, 0)
		up = Vector3(0, 0, -1).rotated(Vector3.UP, angle)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = center + offset.normalized() * 40.0
	_camera.look_at(center, up)
	# 目标徽记放在面向相机的格沿，保持真实深度，错箱覆盖时仍可辨图形。
	var goal_edge := Vector3(offset.x, 0, offset.z)
	if goal_edge.length_squared() < 0.0001:
		goal_edge = Vector3(0, 0, 1).rotated(Vector3.UP, angle)
	var edge_a: Vector3
	var edge_b: Vector3
	if absf(goal_edge.z) >= absf(goal_edge.x):
		edge_a = Vector3(-0.46, -0.38, signf(goal_edge.z) * 0.48)
		edge_b = Vector3(0.46, -0.38, signf(goal_edge.z) * 0.48)
	else:
		edge_a = Vector3(signf(goal_edge.x) * 0.48, -0.38, -0.46)
		edge_b = Vector3(signf(goal_edge.x) * 0.48, -0.38, 0.46)
	for key: String in _entities:
		if key.begins_with("goals:"):
			_entities[key].get_node("Tag").position = edge_a
			_entities[key].get_node("TagPeer").position = edge_b
	# 投影真实可见几何，避免把“全图每处都有最高层”当取景范围。
	var left: float = INF
	var right: float = -INF
	var bottom: float = INF
	var top: float = -INF
	var points: Array[Vector3] = _frame_points
	if points.is_empty(): points = [Vector3.ZERO,Vector3(width,1,depth)]
	for point: Vector3 in points:
		var relative: Vector3 = point - center
		var x: float = relative.dot(_camera.basis.x)
		var y: float = relative.dot(_camera.basis.y)
		left = minf(left,x); right = maxf(right,x)
		bottom = minf(bottom,y); top = maxf(top,y)
	var shift: Vector3 = _camera.basis.x * (left+right)/2.0 + _camera.basis.y * (bottom+top)/2.0
	_camera.position += shift
	var aspect: float = maxf(size.x,1) / maxf(size.y,1)
	_camera.size = maxf(2.0,maxf(top-bottom,(right-left)/aspect)*1.08)
	_camera.far = 1000

func screen_direction(direction: String) -> String:
	# 斜视中的格轴投影不是垂直的。以相机屏幕右轴选择更水平的格轴，
	# 另一轴分配上下，构成双射；用真实 basis 点积决定正负，俯视也适用。
	if not is_instance_valid(_camera) or direction not in ["U", "D", "L", "R"]:
		return direction
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK]
	var horizontal: int = 0 if absf(_camera.basis.x.dot(axes[0])) >= absf(_camera.basis.x.dot(axes[1])) else 1
	var index: int = horizontal if direction in ["L", "R"] else 1 - horizontal
	var projection: float = _camera.basis.x.dot(axes[index]) if direction in ["L", "R"] else _camera.basis.y.dot(axes[index])
	var positive: bool = projection > 0
	if direction in ["L", "D"]:
		positive = not positive
	return ("R" if positive else "L") if index == 0 else ("D" if positive else "U")


func _show_springs(definition: Dictionary, state: Dictionary) -> void:
	if is_instance_valid(_spring_display):
		_world.remove_child(_spring_display)
		_spring_display.queue_free()
	_spring_display = Node3D.new()
	_world.add_child(_spring_display)
	# 元素地形用单网格平面符号；与目标共格时缩到内侧角落，留出目标中心。
	for cell: Vector3i in _cells:
		if _cells[cell] not in [6, 7, 8, 9]: continue
		var mark: MeshInstance3D = _assets.terrain_marker(_cells[cell])
		mark.position = Vector3(cell.x + 0.5, cell.y + 1.025, cell.z + 0.5)
		var has_goal: bool = definition.goals.any(func(goal: Dictionary) -> bool:
			return goal.map_id == state.active_map_id and Space.from_array(goal.position) == Vector3i(cell.x,cell.z,cell.y+1))
		mark.set_meta("goal_shared",has_goal)
		if has_goal:
			mark.scale = Vector3.ONE * 0.45
			mark.position += Vector3(0.23,0,0.23)
		_spring_display.add_child(mark)
	for spring: Dictionary in definition.get("features", []):
		if spring.map_id != state.active_map_id: continue
		if spring.get("kind") == "magnet":
			var mount := Node3D.new()
			_spring_display.add_child(mount)
			var origin: Vector3i = _cell(spring.position)
			mount.position = _world_position(origin)
			var color := Color("8edfff") if spring.mode == "attract" else Color("ffb06a")
			mount.rotation_degrees.y = {"R":0,"D":-90,"L":180,"U":90}[spring.direction]
			mount.add_child(_assets.feature_asset("magnet",spring.mode))
			var label := Label3D.new()
			label.font = DISPLAY_FONT
			label.text = "吸" if spring.mode == "attract" else "斥"
			label.font_size = 48
			label.pixel_size = 0.009
			label.position.y = 0.82
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			mount.add_child(label)
			var world = load("res://scripts/core/voxel_world.gd").new(definition,state)
			var direction: Vector3i = {"R":Vector3i.RIGHT,"L":Vector3i.LEFT,"D":Vector3i(0,1,0),"U":Vector3i(0,-1,0)}[spring.direction]
			var axis := Vector3(direction.x,0,direction.y)
			var motion: Vector3 = -axis if spring.mode == "attract" else axis
			var arrow_center: Vector3 = _world_position(origin) + axis * 0.8 + Vector3(0,0.55,0)
			_part(_spring_display,"mag_arrow_" + str(spring.mode) + str(direction),Vector3(absf(axis.x)*0.6+0.06,0.07,absf(axis.z)*0.6+0.06),arrow_center,color)
			for sign_value: float in [-1.0,1.0]:
				var tip := _part(_spring_display,"mag_tip_"+str(spring.mode),Vector3(0.28,0.07,0.07),arrow_center+motion*0.22+Vector3(-motion.z,0,motion.x)*sign_value*0.08,color)
				tip.rotation.y = -atan2(motion.z,motion.x)+sign_value*PI/4
			var blocked: bool = false
			for step: int in range(1,int(spring.get("range",3))+1):
				var ray: Vector3i = origin + direction * step
				if not world.in_bounds(state.active_map_id,ray): break
				# 角色不屏蔽磁场；实线显示有效段，灰色短划显示遮挡后的射程。
				blocked = blocked or world.is_solid(state.active_map_id,ray)
				_part(_spring_display,"mag_ray_blocked" if blocked else "mag_ray_active",Vector3(0.11 if blocked else 0.22,0.05,0.11 if blocked else 0.22),_world_position(ray)+Vector3(0,-0.4,0),Color("65737b") if blocked else color)
				blocked = blocked or not world.box_at(state.active_map_id,ray).is_empty()
			continue
		if spring.get("kind") == "glue":
			var dispenser := Node3D.new()
			_spring_display.add_child(dispenser)
			dispenser.position = _world_position(_cell(spring.position))
			dispenser.rotation_degrees.y = {"R": 0, "D": -90, "L": 180, "U": 90}[spring.direction]
			var color := Color("75d69a") if spring.mode == "bond" else Color("eead71")
			dispenser.add_child(_assets.feature_asset("glue",spring.mode,state.get("automatic_consumed",[]).has(spring.id)))
			var label := Label3D.new()
			label.font = DISPLAY_FONT
			label.text = "组合胶台" if spring.mode == "bond" else ("拆胶面" if spring.mode == "split" else "固定粘胶")
			var exhausted: bool = state.get("automatic_consumed",[]).has(spring.id)
			if definition.required_features.has("automatic_mechanisms"):
				label.text = "×" if exhausted else ("合" if spring.mode == "bond" else "拆")
				for slot: Vector3i in load("res://scripts/core/automatic_rules.gd").slots(spring):
					_part(_spring_display,"glue_slot",Vector3(0.85,0.04,0.85),_world_position(Vector3i(slot.x,slot.y,slot.z))+Vector3(0,-0.43,0),Color("72767e") if exhausted else color)
			# 胶面消耗后只标不可用；定义中的持续时长不是剩余次数/剩余回合。
			if not exhausted and int(spring.get("turns", 0)) > 0: label.text += " · %d回合" % int(spring.turns)
			label.font_size = 48
			label.pixel_size = 0.009
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.position.y = 0.80
			dispenser.add_child(label)
			continue
		if spring.get("kind") == "portal":
			var pad := Node3D.new()
			_spring_display.add_child(pad)
			pad.position = _world_position(_cell(spring.position)) + Vector3(0, -0.44, 0)
			var tint: Color = [Color("d8a1f5"), Color("f3b079"), Color("81d3b4"), Color("92b8f0")][absi(str(spring.pair_id).hash()) % 4]
			for radius: float in [0.28, 0.43]:
				for index: int in range(12):
					var angle: float = TAU * index / 12.0
					var segment := _part(pad, "portal_segment", Vector3(0.13, 0.045, 0.07), Vector3(cos(angle) * radius, 0, sin(angle) * radius), tint)
					segment.rotation.y = -angle + PI * 0.5
			var tag := Label3D.new()
			tag.font = DISPLAY_FONT
			var pairs: Array[String] = []
			for feature: Dictionary in definition.features:
				if feature.kind == "portal" and not pairs.has(str(feature.pair_id)): pairs.append(str(feature.pair_id))
			pairs.sort()
			tag.text = str(pairs.find(str(spring.pair_id))+1)
			tag.font_size = 48
			tag.pixel_size = 0.009
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.position.y = 0.22
			pad.add_child(tag)
			continue
		if spring.get("kind") == "ice":
			var surface := Node3D.new()
			_spring_display.add_child(surface)
			surface.position = _world_position(_cell(spring.position)) + Vector3(0, -0.47, 0)
			_part(surface, "ice_surface", Vector3(0.94, 0.035, 0.94), Vector3.ZERO, Color("75bcd3"))
			for offset: float in [-0.22, 0.22]:
				var streak := _part(surface, "ice_crystal", Vector3(0.40, 0.025, 0.045), Vector3(offset, 0.03, offset), Color("d5f5ff"))
				streak.rotation_degrees.y = 45
			continue
		if spring.get("kind") != "spring": continue
		var mount := Node3D.new()
		_spring_display.add_child(mount)
		mount.position = _world_position(_cell(spring.position))
		mount.rotation_degrees.y = {"R": 0, "D": -90, "L": 180, "U": 90}[spring.direction]
		mount.add_child(_assets.feature_asset("spring"))
		_part(mount, "spring_arrow", Vector3(0.75, 0.07, 0.09), Vector3(0.10, 0.30, 0), Color("e2d5ff"))
		for offset: float in [-0.10, 0.10]:
			var tip := _part(mount, "spring_tip", Vector3(0.26, 0.07, 0.08), Vector3(0.40, 0.30, offset), Color("e2d5ff"))
			tip.rotation_degrees.y = 45 if offset < 0 else -45
		var label := Label3D.new()
		label.font = DISPLAY_FONT
		label.text = str(int(spring.range))
		label.font_size = 48
		label.pixel_size = 0.009
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = Vector3(0, 0.95, 0)
		mount.add_child(label)

	if definition.required_features.has("automatic_mechanisms"):
		var claims: Dictionary = load("res://scripts/core/automatic_rules.gd").magnetic_intents(definition,state)
		for id: String in claims:
			if claims[id].size() < 2: continue
			var balance := Label3D.new()
			balance.font = DISPLAY_FONT
			balance.text = "⇆"
			balance.font_size = 48
			balance.pixel_size = 0.009
			balance.position = _world_position(state.boxes[id])+Vector3(0,0.9,0)
			balance.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_spring_display.add_child(balance)
	# 组合信息只读来自权威态；连接带与重量提示不参与物理/规则。
	for group: Dictionary in state.get("glue_groups", {}).values():
		var members: Array = group.members
		var center := Vector3.ZERO
		var weight: int = 0
		for id: String in members:
			var point: Vector3 = _world_position(state.boxes[id])
			center += point
			_part(_spring_display, "glue_band", Vector3(1.02, 0.07, 0.12), point + Vector3(0, 0.44, 0), Color("73e1a4"))
			for box: Dictionary in definition.boxes:
				if box.id == id: weight += int(box.weight)
		for first: int in range(members.size()):
			for second: int in range(first + 1, members.size()):
				var a: Vector3 = _world_position(state.boxes[members[first]])
				var b: Vector3 = _world_position(state.boxes[members[second]])
				if a.distance_to(b) > 1.01: continue
				_part(_spring_display, "glue_link", Vector3(absf(a.x - b.x) + 0.12, 0.08, absf(a.z - b.z) + 0.12), (a + b) * 0.5 + Vector3(0, 0.44, 0), Color("b9f4ce"))
		var tag := Label3D.new()
		tag.font = DISPLAY_FONT
		tag.text = "固" if not str(group.anchor).is_empty() else "组"
		if group.has("turns_left"): tag.text += " · 余%d" % int(group.turns_left)
		tag.font_size = 48
		tag.pixel_size = 0.009
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = center / members.size() + Vector3(0, 1.02, 0)
		_spring_display.add_child(tag)
