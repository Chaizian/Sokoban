extends RefCounted
## 项目原创的低多边形工业体素资产；只生成展示几何，不参与碰撞与规则。
var _materials: Dictionary = {}
var _meshes: Dictionary = {}

func _material(color: Color, metal: bool = false, glow: bool = false) -> StandardMaterial3D:
	var key: String = color.to_html()+str(metal)+str(glow)
	if not _materials.has(key):
		var value := StandardMaterial3D.new()
		value.albedo_color = color
		# 无环境反射贴图时保留足够漫反射，让金属箱侧面与顶标均可读。
		value.roughness = 0.48 if metal else 0.82
		value.metallic = 0.35 if metal else 0.0
		if glow: value.emission_enabled = true; value.emission = color*0.45
		_materials[key] = value
	return _materials[key]

func _part(root: Node3D, name: String, size: Vector3, at: Vector3, color: Color, metal: bool = false, glow: bool = false) -> MeshInstance3D:
	var key: String = str(size)
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		_meshes[key] = mesh
	var part := MeshInstance3D.new()
	part.name = name
	part.mesh = _meshes[key]
	part.material_override = _material(color,metal,glow)
	part.position = at
	root.add_child(part)
	return part

func _cylinder(root: Node3D, name: String, radius: float, height: float, at: Vector3, color: Color, top: float = -1, metal: bool = false, sides: int = 8) -> MeshInstance3D:
	var key: String = "cylinder:%s:%s:%s:%s" % [radius,height,top,sides]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = radius
		mesh.top_radius = radius if top < 0 else top
		mesh.height = height
		mesh.radial_segments = sides
		_meshes[key] = mesh
	var part := MeshInstance3D.new()
	part.name = name
	part.mesh = _meshes[key]
	part.material_override = _material(color,metal)
	part.position = at
	root.add_child(part)
	return part

const PALETTE: Dictionary = {
	"wood":[Color("94622e"),Color("c18b49"),Color("ffe7b9")],
	"metal":[Color("526c86"),Color("829bb1"),Color("e1edf5")],
	"water":[Color("216992"),Color("388fbe"),Color("d1f0ff")],
	"fire":[Color("a13b2d"),Color("d75e3b"),Color("ffe6bb")],
	"ice":[Color("6aafbd"),Color("a7d8df"),Color("f4ffff")]}

func box_asset(entry: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Art"
	var element: String = str(entry.get("element","none"))
	var metallic: bool = entry.get("material","wood") == "metal"
	var family: String = element if element != "none" else ("metal" if metallic else "wood")
	var colors: Array = PALETTE[family]
	root.set_meta("family",family)
	root.set_meta("metal",metallic)
	root.set_meta("weight",int(entry.get("weight",1)))
	root.set_meta("top_icon",{"wood":"parcel","metal":"magnet","water":"droplet","fire":"flame","ice":"snowflake"}[family])
	# 所有箱体统一体积和包角；主色、顶盖和图标属于同一色系。
	_part(root,"Body",Vector3(0.72,0.70,0.72),Vector3(0,-0.07,0),colors[0],metallic)
	_part(root,"Lid",Vector3(0.79,0.08,0.79),Vector3(0,0.33,0),colors[1],metallic)
	_part(root,"Foot",Vector3(0.78,0.08,0.78),Vector3(0,-0.45,0),colors[0].darkened(0.28),metallic)
	for x: float in [-0.35,0.35]:
		for z: float in [-0.35,0.35]: _part(root,"Corner",Vector3(0.13,0.72,0.13),Vector3(x,-0.07,z),colors[1],metallic)
	_part(root,"IconPlate",Vector3(0.61,0.022,0.61),Vector3(0,0.386,0),colors[0].darkened(0.10))
	var icon := Node3D.new()
	icon.name = "TopIcon"
	root.add_child(icon)
	match family:
		"water": _polygon(icon,"Droplet",PackedVector2Array([Vector2(0,-0.24),Vector2(-0.15,-0.04),Vector2(-0.18,0.10),Vector2(-0.11,0.21),Vector2(0.11,0.21),Vector2(0.18,0.10),Vector2(0.15,-0.04)]),colors[2])
		"fire":
			_polygon(icon,"Flame",PackedVector2Array([Vector2(0,-0.24),Vector2(-0.03,-0.05),Vector2(-0.12,-0.13),Vector2(-0.19,0.05),Vector2(-0.12,0.21),Vector2(0.12,0.21),Vector2(0.19,0.07),Vector2(0.10,-0.13),Vector2(0.07,0.03)]),colors[2])
			_polygon(icon,"FlameCore",PackedVector2Array([Vector2(0,0.01),Vector2(-0.07,0.14),Vector2(0,0.19),Vector2(0.07,0.14)]),colors[1],0.422)
		"ice":
			for i: int in range(3):
				var axis := Vector2.from_angle(i*PI/3)
				_stroke(icon,"SnowAxis",-axis*0.23,axis*0.23,0.045,colors[2])
				for sign_value: float in [-1,1]:
					var tip: Vector2 = axis*sign_value*0.19
					for angle: float in [-PI/3,PI/3]: _stroke(icon,"SnowBranch",tip,tip-axis.rotated(angle)*sign_value*0.09,0.028,colors[2])
		"metal": _magnet_icon(icon,colors[2])
		_:
			for x: float in [-0.21,0.21]: _stroke(icon,"ParcelEdge",Vector2(x,-0.21),Vector2(x,0.21),0.045,colors[2])
			for z: float in [-0.21,0.21]: _stroke(icon,"ParcelEdge",Vector2(-0.21,z),Vector2(0.21,z),0.045,colors[2])
			_stroke(icon,"ParcelSeam",Vector2(0,-0.21),Vector2(0,0.21),0.055,colors[2])
	if metallic and element != "none":
		var badge := Node3D.new()
		badge.name = "MetalCornerIcon"
		badge.position = Vector3(0.255,0.012,0.255)
		badge.scale = Vector3.ONE*0.30
		root.add_child(badge)
		# 抵消缩放后的图标高度，二级属性留在顶盖角落。
		badge.position.y += 0.29
		_magnet_icon(badge,colors[2])
	if int(entry.get("weight",1)) == 2:
		_part(root,"HeavyFoot",Vector3(0.88,0.10,0.88),Vector3(0,-0.44,0),colors[0].darkened(0.22),true)
	return root

func terrain_marker(kind: int) -> MeshInstance3D:
	# 地面符号合为单网格，避免逐格文字与目标中心相互遮挡。
	var key: String = "terrain_marker:%d" % kind
	if not _meshes.has(key):
		var strokes: Array[PackedVector2Array] = []
		if kind == 6:
			strokes.append(PackedVector2Array([Vector2(-0.22,0.32),Vector2(-0.08,0.08),Vector2(-0.22,-0.08),Vector2(0.04,-0.16),Vector2(0.14,-0.32)]))
			strokes.append(PackedVector2Array([Vector2(-0.08,0.08),Vector2(0.28,0.18)]))
			strokes.append(PackedVector2Array([Vector2(-0.22,-0.08),Vector2(-0.32,-0.25)]))
		elif kind == 8:
			for y: float in [-0.22,0.0,0.22]:
				var path := PackedVector2Array()
				for x: int in range(5): path.append(Vector2(-0.32+x*0.16,y+(0.04 if x%2==0 else -0.04)))
				strokes.append(path)
		elif kind == 7:
			for axis: Vector2 in [Vector2.RIGHT,Vector2(0.5,0.866),Vector2(-0.5,0.866)]:
				strokes.append(PackedVector2Array([-axis*0.32,axis*0.32]))
		elif kind == 9:
			for y: float in [-0.13,0.13]:
				strokes.append(PackedVector2Array([Vector2(-0.3,y),Vector2(0.3,y)]))
			strokes.append(PackedVector2Array([Vector2(-0.13,-0.28),Vector2(-0.3,-0.13),Vector2(-0.13,0.02)]))
			strokes.append(PackedVector2Array([Vector2(0.13,-0.02),Vector2(0.3,0.13),Vector2(0.13,0.28)]))
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for path: PackedVector2Array in strokes:
			for i: int in range(path.size()-1):
				var a: Vector2 = path[i]
				var b: Vector2 = path[i+1]
				var edge: Vector2 = (b-a).orthogonal().normalized()*0.023
				for point: Vector2 in [a-edge,a+edge,b+edge,a-edge,b+edge,b-edge]:
					surface.set_normal(Vector3.UP)
					surface.add_vertex(Vector3(point.x,0.0,point.y))
		_meshes[key] = surface.commit()
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = {6:Color("ffe7a3"),7:Color("e0fbff"),8:Color("c3f0ff"),9:Color("efffff")}[kind]
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = material
	var marker := MeshInstance3D.new()
	marker.name = "TerrainMarker"
	marker.mesh = _meshes[key]
	marker.material_override = _materials[key]
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.set_meta("terrain_kind",kind)
	return marker

func _polygon(root: Node3D, name: String, points: PackedVector2Array, color: Color, height: float = 0.414) -> void:
	var key: String = "icon:"+str(points)
	if not _meshes.has(key):
		var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(points)
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for index: int in triangles:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(points[index].x,0,points[index].y))
		_meshes[key] = surface.commit()
	var part := MeshInstance3D.new()
	part.name = name
	part.mesh = _meshes[key]
	var material: StandardMaterial3D = _material(color)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	part.material_override = material
	part.position.y = height
	root.add_child(part)

func _stroke(root: Node3D, name: String, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var middle: Vector2 = (a+b)/2
	var part := _part(root,name,Vector3(a.distance_to(b),0.012,width),Vector3(middle.x,0.414,middle.y),color)
	part.rotation.y = -a.angle_to_point(b)

func _magnet_icon(root: Node3D, color: Color) -> void:
	_stroke(root,"MagnetLeft",Vector2(-0.16,-0.22),Vector2(-0.16,0.14),0.085,color)
	_stroke(root,"MagnetRight",Vector2(0.16,-0.22),Vector2(0.16,0.14),0.085,color)
	_stroke(root,"MagnetBridge",Vector2(-0.16,0.14),Vector2(0.16,0.14),0.085,color)

func feature_asset(kind: String, mode: String = "", spent: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "MechanismArt"
	root.set_meta("family",kind+":"+mode)
	if kind == "magnet":
		_part(root,"MagnetBase",Vector3(0.78,0.08,0.76),Vector3(0,-0.44,0),Color("3b4a5b"),true)
		for z: float in [-0.20,0.20]: _part(root,"MagnetStand",Vector3(0.14,0.60,0.16),Vector3(-0.25,-0.14,z),Color("596b7d"),true)
		for z: float in [-0.25,0.25]:
			_part(root,"MagnetArm",Vector3(0.61,0.22,0.18),Vector3(0.07,0.24,z),Color("525e73"),true)
			_part(root,"PoleTip",Vector3(0.17,0.27,0.22),Vector3(0.40,0.24,z),Color("d87362") if z<0 else Color("72b8da"),true)
		_part(root,"MagnetBridge",Vector3(0.17,0.22,0.68),Vector3(-0.27,0.24,0),Color("758396"),true)
	elif kind == "spring":
		_part(root,"SpringBackplate",Vector3(0.10,0.90,0.70),Vector3(-0.32,0,0),Color("46576b"),true)
		for x: float in [-0.18,0.0,0.18]:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.15
			ring.outer_radius = 0.24
			ring.rings = 8
			ring.ring_segments = 6
			var coil := MeshInstance3D.new()
			coil.name = "SpringCoil"
			coil.mesh = ring
			coil.material_override = _material(Color("a899dc"),true)
			coil.rotation.z = PI/2
			coil.position = Vector3(x,0.08,0)
			root.add_child(coil)
		_part(root,"SpringPiston",Vector3(0.12,0.54,0.57),Vector3(0.37,0.08,0),Color("ddd6ed"),true)
	elif kind == "glue":
		var color: Color = Color("68746e") if spent else (Color("78b84f") if mode != "split" else Color("d8954c"))
		_part(root,"GlueBackplate",Vector3(0.12,0.84,0.64),Vector3(-0.23,-0.02,0),Color("455a53"),true)
		if mode == "split":
			for z: float in [-0.23,0.23]:
				var jaw := _part(root,"SplitJaw",Vector3(0.58,0.15,0.13),Vector3(0.07,0.10,z),color,true)
				jaw.rotation.y = 0.22 if z<0 else -0.22
		else:
			var pad := _cylinder(root,"AdhesivePad",0.28,0.10,Vector3(0.08,0.06,0),color)
			pad.rotation.z = PI/2
			for z: float in [-0.17,0.17]: _part(root,"GlueDrip",Vector3(0.13,0.24,0.12),Vector3(0.13,-0.22,z),color)
	return root
