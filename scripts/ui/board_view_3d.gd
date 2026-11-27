extends Control
## 只读 schema3 视图；显示对象绝不回写定义/状态。方向名为 U/D/L/R。
signal camera_changed
const GoalRules = preload("res://scripts/core/goal_rules.gd")
const TAG_LABELS: Dictionary = {"circle": "○ 圆", "triangle": "△ 三角", "square": "□ 方"}
const TAG_COLORS: Dictionary = {"circle": Color("ffcb75"), "triangle": Color("8ed8ff"), "square": Color("e6b3ff")}

var camera_quadrant: int = 0
var camera_preset: String = "gameplay"
const CAMERA_PRESETS: Array[String] = ["classic", "gameplay", "near_top"]
var top_view: bool = false
var cutaway_walls: bool = true
var _last_definition: Dictionary = {}
var _last_state: Dictionary = {}
var _viewport: SubViewport
var _world: Node3D
var _camera: Camera3D
var _grid: GridMap
var _cells: Dictionary = {}
var _entities: Dictionary = {}
var _meshes: Dictionary = {}
var _materials: Dictionary = {}
var _break_preview: Node3D
var _spring_display: Node3D
var _hazard_display: Node3D
var _wall_edges: Node3D
var _wall_footprints: Dictionary = {}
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
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_4X
	container.add_child(_viewport)
	_world = Node3D.new()
	_viewport.add_child(_world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("182733")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("bdd5e2")
	settings.ambient_light_energy = 0.65
	settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = settings
	_world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.light_color = Color("fff0d5")
	light.light_energy = 1.35
	light.shadow_enabled = true
	_world.add_child(light)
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
		var color := Color("657a80")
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
		library.set_item_mesh(i, _box_mesh("terrain%d" % i, dimensions, _material("terrain%d" % i, color)))
		library.set_item_mesh_transform(i, Transform3D(Basis.IDENTITY, offset))
	_grid.mesh_library = library
	_world.add_child(_grid)
	resized.connect(_fit_camera)
	_fit_camera()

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

func _make_entity(kind: String) -> Node3D:
	var node := Node3D.new()
	_world.add_child(node)
	if kind == "box":
		var crate_color := Color("788d9c") if _last_definition.get("required_features", []).has("hazard_jets") else Color("ac713b")
		_part(node, "wood", Vector3(0.72, 0.70, 0.72), Vector3(0, -0.13, 0), crate_color)
		for y in [-0.44, 0.18]:
			for z in [-0.37, 0.37]:
				_part(node, "rail", Vector3(0.81, 0.10, 0.08), Vector3(0, y, z), Color("e9be78"))
		for x in [-0.35, 0.35]:
			_part(node, "post", Vector3(0.10, 0.78, 0.80), Vector3(x, -0.13, 0), Color("dba45f"))
		for z in [-0.405, 0.405]:
			for angle in [-45, 45]:
				var brace := _part(node, "brace", Vector3(0.08, 0.78, 0.035), Vector3(0, -0.13, z), Color("f4cd8b"))
				brace.rotation_degrees.z = angle
		_part(node, "lid", Vector3(0.10, 0.04, 0.70), Vector3(0, 0.24, 0), Color("f4cd8b"))
		var badge := _part(node, "matched", Vector3(0.38, 0.05, 0.38), Vector3(0, 0.28, 0), Color("8cf2cb"))
		badge.name = "Matched"
		var water := Label3D.new()
		water.name = "Water"
		water.text = "≈ 水"
		water.font_size = 48
		water.modulate = Color("8feaff")
		water.position.y = 0.48
		water.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		water.visible = false
		node.add_child(water)
		var fire := Label3D.new()
		fire.name = "Fire"
		fire.text = "♨ 火"
		fire.font_size = 48
		fire.modulate = Color("ffb35c")
		fire.position.y = 0.48
		fire.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		fire.visible = false
		node.add_child(fire)
		var ice := Label3D.new()
		ice.name = "Ice"
		ice.text = "❄ 冰"
		ice.font_size = 48
		ice.modulate = Color("a0eeff")
		ice.position.y = 0.48
		ice.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ice.visible = false
		node.add_child(ice)
		var metal := Label3D.new()
		metal.name = "Metal"
		metal.text = "▣ 金属"
		metal.font_size = 44
		metal.position.y = 0.48
		metal.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		metal.visible = false
		node.add_child(metal)
		var weight := Label3D.new()
		weight.name = "Weight"
		weight.text = "重2"
		weight.font_size = 44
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
		for x in [-0.12, 0.12]:
			_part(node, "boot", Vector3(0.16, 0.25, 0.24), Vector3(x, -0.36, 0), Color("263f51"))
			_part(node, "arm", Vector3(0.12, 0.33, 0.16), Vector3(x * 2, -0.02, 0), Color("59bfc9"))
		var strength := Label3D.new()
		strength.name = "Strength"
		strength.text = "力2"
		strength.font_size = 44
		strength.position.y = 0.85
		strength.modulate = Color("ffda8c")
		strength.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		strength.visible = false
		node.add_child(strength)
	else:
		for x in [-0.43, 0.43]:
			_part(node, "goal_side", Vector3(0.07, 0.035, 0.91), Vector3(x, -0.475, 0), Color("8cf2cb"))
		for z in [-0.43, 0.43]:
			_part(node, "goal_end", Vector3(0.80, 0.035, 0.07), Vector3(0, -0.475, z), Color("8cf2cb"))
		var diamond := _part(node, "goal_mark", Vector3(0.20, 0.025, 0.20), Vector3(0, -0.47, 0), Color("8cf2cb"))
		diamond.rotation.y = PI / 4
	if kind in ["box", "goal"]:
		var tag_badge := Label3D.new()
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
	_last_definition = definition
	_last_state = state
	if not is_node_ready():
		return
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
				_display_tag(entity, str(entry.get("tag", "neutral")), false)
				entity.get_node("Water").visible = entry.get("element", "none") == "water"
				entity.get_node("Fire").visible = entry.get("element", "none") == "fire"
				entity.get_node("Ice").visible = entry.get("element", "none") == "ice"
				entity.get_node("Metal").visible = entry.get("material", "wood") == "metal"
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

func _fit_camera() -> void:
	if not is_instance_valid(_camera):
		return
	var width: float = float(_bounds.get("width", 1))
	var depth: float = float(_bounds.get("depth", 1))
	var low: float = 0.0
	var high: float = 1.1
	# 按可见内容取景，避免合法高度上限里的空空气把第一章缩得过小。
	for cell: Vector3i in _cells:
		low = minf(low, float(cell.y))
		high = maxf(high, float(cell.y) + 1.0)
	for entity: Node3D in _entities.values():
		low = minf(low, entity.position.y - 0.5)
		high = maxf(high, entity.position.y + 0.6)
	var center := Vector3(width / 2, (low + high) / 2, depth / 2)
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
	# 用实际相机基底投影边界八角，按控件宽高比保留两侧安全边距。
	var projected_width: float = 0
	var projected_height: float = 0
	var aspect: float = maxf(size.x, 1) / maxf(size.y, 1)
	for x in [0.0, width]:
		for z in [0.0, depth]:
			for y in [low, high + 0.5]:
				var relative := Vector3(x, y, z) - center
				projected_width = maxf(projected_width, absf(relative.dot(_camera.basis.x)) * 2)
				projected_height = maxf(projected_height, absf(relative.dot(_camera.basis.y)) * 2)
	_camera.size = maxf(2.0, maxf(projected_height, projected_width / aspect) * 1.16)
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
	# 热面除颜色外使用锯齿标记，冷却后标记随真实地形消失。
	for cell: Vector3i in _cells:
		if _cells[cell] not in [6, 7, 8, 9]: continue
		var mark := Label3D.new()
		mark.text = {6:"≋ 热", 7:"❄ 冰障", 8:"≈ 水域", 9:"⇄ 冻面"}[_cells[cell]]
		mark.font_size = 40
		mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		mark.position = Vector3(cell.x + 0.5, cell.y + 1.02, cell.z + 0.5)
		_spring_display.add_child(mark)
	for spring: Dictionary in definition.get("features", []):
		if spring.map_id != state.active_map_id: continue
		if spring.get("kind") == "magnet":
			var mount := Node3D.new()
			_spring_display.add_child(mount)
			var origin: Vector3i = _cell(spring.position)
			mount.position = _world_position(origin)
			var color := Color("8edfff") if spring.mode == "attract" else Color("ffb06a")
			for dx: float in [-0.27,0.27]: _part(mount,"mag_arm_" + str(spring.mode),Vector3(0.15,0.22,0.7),Vector3(dx,0.49,0),color)
			_part(mount,"mag_cross_" + str(spring.mode),Vector3(0.68,0.22,0.15),Vector3(0,0.49,-0.28),color)
			var label := Label3D.new()
			label.text = ("吸近" if spring.mode == "attract" else "斥远") + " · " + str(spring.direction)
			label.font_size = 38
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
			for step: int in range(1,4):
				var ray: Vector3i = origin + direction * step
				if not world.in_bounds(state.active_map_id,ray):break
				_part(_spring_display,"mag_ray_" + str(spring.mode),Vector3(0.17,0.05,0.17),_world_position(ray)+Vector3(0,-0.4,0),color)
				if world.is_solid(state.active_map_id,ray) or not world.occupant_at(state.active_map_id,ray).is_empty():break
			continue
		if spring.get("kind") == "glue":
			var dispenser := Node3D.new()
			_spring_display.add_child(dispenser)
			dispenser.position = _world_position(_cell(spring.position))
			dispenser.rotation_degrees.y = {"R": 0, "D": -90, "L": 180, "U": 90}[spring.direction]
			var color := Color("75d69a") if spring.mode == "bond" else Color("eead71")
			_part(dispenser, "glue_pad", Vector3(0.24, 0.38, 0.65), Vector3(0.40, 0.03, 0), color)
			for offset: float in [-0.18, 0.18]:
				_part(dispenser, "glue_bar", Vector3(0.60, 0.08, 0.09), Vector3(0.15, 0.28, offset), Color("d0f5d8"))
			var label := Label3D.new()
			label.text = "组合胶台" if spring.mode == "bond" else "固定粘胶"
			if int(spring.get("turns", 0)) > 0: label.text += " · %d回合" % int(spring.turns)
			label.font_size = 28
			label.pixel_size = 0.007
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
			tag.text = str(spring.pair_id).left(8)
			tag.font_size = 28
			tag.pixel_size = 0.006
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
		# 低墙剖切下保留独立线圈和箭头，不重新遮挡整面墙。
		for offset: float in [-0.22, 0.0, 0.22]:
			_part(mount, "spring_coil", Vector3(0.10, 0.36, 0.54), Vector3(offset, 0.04, 0), Color("ae9af2"))
		_part(mount, "spring_arrow", Vector3(0.75, 0.07, 0.09), Vector3(0.10, 0.30, 0), Color("e2d5ff"))
		for offset: float in [-0.10, 0.10]:
			var tip := _part(mount, "spring_tip", Vector3(0.26, 0.07, 0.08), Vector3(0.40, 0.30, offset), Color("e2d5ff"))
			tip.rotation_degrees.y = 45 if offset < 0 else -45
		var label := Label3D.new()
		label.text = "%d格 / 承载%d" % [spring.range, spring.capacity]
		label.font_size = 32
		label.pixel_size = 0.008
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = Vector3(0, 0.95, 0)
		mount.add_child(label)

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
		tag.text = ("粘墙" if not str(group.anchor).is_empty() else "组合") + " · 重%d" % weight
		if group.has("turns_left"): tag.text += " · 余%d" % int(group.turns_left)
		tag.font_size = 30
		tag.pixel_size = 0.007
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = center / members.size() + Vector3(0, 1.02, 0)
		_spring_display.add_child(tag)
