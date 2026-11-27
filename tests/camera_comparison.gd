extends SceneTree
const View = preload("res://scripts/ui/board_view_3d.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var loaded: Dictionary = Loader.load_file("res://data/levels/c01_01.json")
	if not loaded.ok:
		printerr("CAMERA FAIL: fixture")
		quit(1)
		return
	var state: Dictionary = Rules.build_initial_state(loaded.definition)
	var initial_hash: String = Rules.fingerprint(state)
	var view := View.new()
	root.add_child(view)
	view.display(loaded.definition, state)
	check(view.camera_preset == "gameplay", "default approved camera camera")
	var expected: Array = [["U", "D", "L", "R"], ["L", "R", "D", "U"], ["D", "U", "R", "L"], ["R", "L", "U", "D"]]
	for preset: String in View.CAMERA_PRESETS:
		view.set_camera_preset(preset)
		check(view.camera_preset == preset and view.camera_quadrant == 0, "preset selected")
		for top: bool in [false, true]:
			view.set_top_view(top)
			for quadrant: int in range(4):
				for index: int in range(4):
					check(view.screen_direction(["U", "D", "L", "R"][index]) == expected[quadrant][index], "screen input mapping")
				for dimensions: Vector2 in [Vector2(960, 600), Vector2(360, 260), Vector2(260, 600)]:
					view.size = dimensions
					await process_frame
					var camera: Camera3D = view._camera
					for x: float in [0.0, 11.0]:
						for z: float in [0.0, 9.0]:
							for y: float in [-1.0, 1.6]:
								var point := Vector3(x, y, z)
								check(not camera.is_position_behind(point) and Rect2(Vector2.ZERO, Vector2(view._viewport.size)).has_point(camera.unproject_position(point)), "orthographic bounds fit")
				view.rotate_camera(1)
	view.set_camera_preset("gameplay")
	view.size = Vector2(960, 600)
	await process_frame
	var center := Vector3(5.5, 0.1, 4.5)
	var origin: Vector2 = view._camera.unproject_position(center)
	var right: Vector2 = view._camera.unproject_position(center + Vector3.RIGHT) - origin
	var north: Vector2 = view._camera.unproject_position(center + Vector3.FORWARD) - origin
	check(right.x > 0 and absf(right.y / right.x) > 0.05 and absf(right.y / right.x) < 0.3, "world X retains mild screen slant")
	check(north.y < 0 and absf(north.x / north.y) > 0.1 and absf(north.x / north.y) < 0.4, "world north retains mild depth slant")
	check(Rules.fingerprint(state) == initial_hash, "all camera operations are read-only")
	view.queue_free()
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await _comparison(loaded.definition, state)
	print("CAMERA_COMPARISON: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _comparison(definition: Dictionary, state: Dictionary) -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1500, 650)
	var background := ColorRect.new()
	background.color = Color("111d26")
	root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	margin.add_child(columns)
	var captions: Array[String] = ["A  原斜视 · 正交", "B  45°俯视/10°偏转 · 正交（默认）", "C  75°近俯视 · 正交"]
	var views: Array[Control] = []
	for index: int in range(3):
		var panel := VBoxContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(panel)
		var label := Label.new()
		label.text = captions[index]
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", Color("efba62"))
		panel.add_child(label)
		var view := View.new()
		view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.add_child(view)
		view.display(definition, state)
		view.set_camera_preset(View.CAMERA_PRESETS[index])
		views.append(view)
	for frame: int in range(12):
		await process_frame
	await RenderingServer.frame_post_draw
	var folder: String = ProjectSettings.globalize_path("res://../.dev-logs/")
	check(root.get_texture().get_image().save_png(folder + "camera-comparison.png") == OK, "comparison saved")
	for index: int in range(3):
		check(views[index]._viewport.get_texture().get_image().save_png(folder + "camera-" + View.CAMERA_PRESETS[index] + ".png") == OK, "preset saved")
	background.queue_free()
	margin.queue_free()
	await process_frame

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CAMERA FAIL: " + message)
