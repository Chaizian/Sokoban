extends SceneTree
const Factory = preload("res://scripts/ui/voxel_asset_factory.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("ART FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(45).timeout.connect(func() -> void: quit(2))
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(960,540) if OS.get_cmdline_user_args().has("--minimum") else Vector2i(1280,720)
	var factory := Factory.new()
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("111d26")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("bdd5e2")
	sky.ambient_light_energy = 0.65
	environment.environment = sky
	world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55,-35,0)
	light.light_color = Color("fff0d5")
	light.light_energy = 1.35
	light.shadow_enabled = true
	world.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.4
	camera.current = true
	world.add_child(camera)
	var center := Vector3(3.75,0,1.7)
	camera.position = center+Vector3(0,1,1).normalized().rotated(Vector3.UP,deg_to_rad(10))*20
	camera.look_at(center)
	var items: Array[Dictionary] = [
		{"name":"普通箱","family":"wood","material":"wood"},
		{"name":"金属箱","family":"metal","material":"metal"},
		{"name":"水箱","family":"water","element":"water"},
		{"name":"火箱","family":"fire","element":"fire"},
		{"name":"冰箱","family":"ice","element":"ice"},
		{"name":"重箱","family":"wood","weight":2},
		{"name":"弹簧","kind":"spring"},
		{"name":"胶合面","kind":"glue","mode":"bond"},
		{"name":"拆胶面","kind":"glue","mode":"split"},
		{"name":"磁体","kind":"magnet","mode":"attract"},
		{"name":"水＋金属","family":"water","element":"water","material":"metal"},
		{"name":"胶面耗尽","kind":"glue","mode":"bond","spent":true}]
	for i: int in range(items.size()):
		var item: Dictionary = items[i]
		var model: Node3D = factory.feature_asset(item.kind,str(item.get("mode","")),item.get("spent",false)) if item.has("kind") else factory.box_asset(item)
		var pieces: Array[Node] = model.find_children("*","MeshInstance3D",true,false)
		var vertices: int = 0
		for piece: MeshInstance3D in pieces:
			vertices += piece.mesh.get_faces().size()
		check(not pieces.is_empty() and pieces.size() <= 40,"bounded model pieces " + item.name)
		check(vertices > 0 and vertices/3 < 3000,"triangle budget " + item.name)
		if not item.has("kind"):
			check(model.has_node("TopIcon") and model.get_node("TopIcon").get_child_count()>0,"top icon geometry " + item.name)
			check(model.get_meta("family")==item.family,"family " + item.name)
			check(model.get_node("Body").mesh.size==Vector3(0.72,0.70,0.72),"common body size " + item.name)
		model.position = Vector3((i%6)*1.5,0,(i/6)*3.4)
		world.add_child(model)
		var base := MeshInstance3D.new()
		var tile := BoxMesh.new()
		tile.size = Vector3(1.1,0.1,1.1)
		base.mesh = tile
		base.position = model.position+Vector3(0,-0.55,0)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("38515f")
		base.material_override = material
		world.add_child(base)
		var caption := Label.new()
		caption.text = item.name
		caption.add_theme_font_size_override("font_size",18)
		caption.position = camera.unproject_position(model.position+Vector3(0,-0.55,0.6))+Vector2(-38,4)
		root.add_child(caption)
	var title := Label.new()
	title.text = "统一箱体 · 顶部图标 · 同色系  /  机关独立造型"
	title.position = Vector2(24,20)
	title.add_theme_font_size_override("font_size",24)
	root.add_child(title)
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/assets-gallery-%d.png"%root.size.x))
	print("ASSET_VISUAL checks=",checks," failures=",failures)
	quit(1 if failures else 0)
