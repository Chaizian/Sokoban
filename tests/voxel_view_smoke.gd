extends SceneTree
## 独立fixture；--capture时读取正式c01_01，仅测试脚本直接构造显示状态。
var _failed: int = 0
var _camera_events: int = 0

func _initialize() -> void:
	create_timer(30).timeout.connect(func() -> void: quit(2))
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		push_error(message)

func _fixture() -> Dictionary:
	var voxels: Array = []
	for x in range(7):
		for y in range(6):
			voxels.append({"position": [x, y, -1], "kind": "stone"})
			if x == 0 or y == 0 or x == 6 or y == 5:
				for h in [0, 1]:
					voxels.append({"position": [x, y, h], "kind": "wall"})
	return {"schema_version": 3, "required_features": ["voxel_grid"], "maps": [{"id": "root", "bounds": {"width": 7, "depth": 6, "min_h": -1, "height": 3}, "voxels": voxels}], "actors": [{"id": "p", "map_id": "root", "position": [2, 3, 0]}], "boxes": [{"id": "b", "map_id": "root", "position": [3, 2, 0], "tag": "neutral"}], "goals": [{"id": "g", "map_id": "root", "position": [4, 2, 0], "tag": "neutral"}]}

func _run() -> void:
	var capture: bool = "--capture" in OS.get_cmdline_user_args()
	var definition: Dictionary = _fixture()
	var state: Dictionary = {"active_map_id": definition.maps[0].id, "actors": {}, "boxes": {}, "cell_overrides": {}}
	for group: String in ["actors", "boxes"]:
		for entry: Dictionary in definition[group]:
			state[group][entry.id] = Vector3i(entry.position[0], entry.position[1], entry.position[2])
	if capture:
		var loader: GDScript = load("res://scripts/core/level_loader.gd")
		var rules: GDScript = load("res://scripts/core/rule_engine.gd")
		var loaded: Dictionary = loader.load_file("res://data/levels/c01_01.json")
		if not loaded.get("ok", false):
			push_error("capture requires valid res://data/levels/c01_01.json")
			quit(1)
			return
		definition = loaded.definition
		state = rules.build_initial_state(definition)
	var before: Dictionary = definition.duplicate(true)
	var script: GDScript = load("res://scripts/ui/board_view_3d.gd")
	var view: Control = script.new()
	root.add_child(view)
	view.size = Vector2(960, 600)
	view.camera_changed.connect(func() -> void: _camera_events += 1)
	view.display(definition, state)
	await process_frame
	var viewport: SubViewport = view.get_child(0).get_child(0)
	var world: Node3D = viewport.get_child(0)
	var grid: GridMap = world.get_child(3)
	var node_count: int = world.get_child_count()
	var library_id: int = grid.mesh_library.get_instance_id()
	var state_before: Dictionary = state.duplicate(true)
	for i in range(100):
		view.display(definition, state)
	_check(world.get_child_count() == node_count, "display leaked nodes")
	_check(grid.mesh_library.get_instance_id() == library_id, "display replaced library")
	_check(definition == before, "display mutated definition")
	_check(state == state_before, "display mutated state")
	view.set_cutaway_walls(false)
	_check(grid.get_cell_item(Vector3i(0, 1, 0)) == 3, "full wall height missing")
	view.set_cutaway_walls(true)
	_check(grid.get_cell_item(Vector3i(0, 1, 0)) == -1, "cutaway did not hide upper wall")
	var expected: Array = [["U", "D", "L", "R"], ["L", "R", "D", "U"], ["D", "U", "R", "L"], ["R", "L", "U", "D"]]
	for top: bool in [false, true]:
		view.set_top_view(top)
		for quadrant in range(4):
			for i in range(4):
				_check(view.screen_direction(["U", "D", "L", "R"][i]) == expected[quadrant][i], "direction projection mismatch")
			var camera: Camera3D = world.get_child(2)
			for dimensions: Vector2 in [Vector2(960, 600), Vector2(360, 260), Vector2(260, 600)]:
				view.size = dimensions
				await process_frame
				for x in [0.0, float(definition.maps[0].bounds.width)]:
					for z in [0.0, float(definition.maps[0].bounds.depth)]:
						for y in [-1.0, 1.1]:
							var projected: Vector2 = camera.unproject_position(Vector3(x, y, z))
							_check(Rect2(Vector2.ZERO, Vector2(viewport.size)).has_point(projected), "board clipped after resize")
			view.rotate_camera(1)
	_check(_camera_events == 12, "camera_changed event count mismatch")
	view.reset_camera()
	if not capture:
		var box_node: Node3D = view._entities["boxes:b"]
		state.boxes.b = Vector3i(4, 2, 0)
		view.display(definition, state)
		_check(box_node.get_node("Matched").visible, "matched goal badge missing")
		state.boxes.b = Vector3i(0, 0, 2)
		view.display(definition, state)
		_check(grid.get_cell_item(Vector3i(0, 1, 0)) == 3 and grid.get_cell_item(Vector3i(1, 1, 0)) == -1, "only loaded wall column retains real support height")
		state.cell_overrides = {"root": {Vector3i(1, 1, -1): "air"}}
		view.display(definition, state)
		_check(grid.get_cell_item(Vector3i(1, -1, 1)) == -1, "override not applied")
		view.display({"maps": []}, {"active_map_id": "empty"})
		await process_frame
		_check(grid.get_used_cells().is_empty(), "map switch retained cells")
		_check(world.get_child_count() == 4, "map switch retained entities")
	else:
		for mode in range(6):
			view.reset_camera()
			view.rotate_camera(mode % 4)
			view.set_top_view(mode == 4)
			view.size = Vector2(360, 260) if mode == 5 else Vector2(960, 600)
			for frame in range(8):
				await process_frame
			await RenderingServer.frame_post_draw
			var image: Image = viewport.get_texture().get_image()
			_check(image.save_png("D:/库洛笔试/.dev-logs/voxel-view-%d.png" % mode) == OK, "capture save failed")
	view.queue_free()
	await process_frame
	print("VOXEL_VIEW_SMOKE failures=", _failed, " capture=", capture)
	quit(1 if _failed else 0)




