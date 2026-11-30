extends SceneTree
## DEMO-POLISH-VISUAL 独立GPU取样，不读取或写入玩家存档。
const Board = preload("res://scripts/ui/board_view_3d.gd")
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("DEMO_VISUAL FAIL: ", label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var phase: String = "before" if args.has("--before") else "after"
	if args.has("--filtered"): phase = "filtered"
	if args.has("--terrain"): phase = "terrain"
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(960,540) if args.has("--minimum") else Vector2i(1280,720)
	print("DEMO_DEVICE ",RenderingServer.get_video_adapter_name()," renderer=",RenderingServer.get_current_rendering_method())
	for id: String in ["c01_01","c02_02","c04_03"]:
		var loaded: Dictionary = Loader.load_file("res://data/levels/%s.json" % id)
		check(loaded.ok,"load " + id)
		if not loaded.ok: continue
		var state: Dictionary = Rules.build_initial_state(loaded.definition)
		var fingerprint: String = Rules.fingerprint(state)
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.display(loaded.definition,state)
		for i: int in 30: await process_frame
		var nodes: int = board.find_children("*","",true,false).size()
		var samples: Array[float] = []
		var last: int = Time.get_ticks_usec()
		for i: int in 60:
			await process_frame
			var now: int = Time.get_ticks_usec()
			samples.append((now-last)/1000.0)
			last = now
		check(nodes == board.find_children("*","",true,false).size(),"idle node count stable " + id)
		check(fingerprint == Rules.fingerprint(state),"display preserves state " + id)
		check(board._viewport.msaa_3d == Viewport.MSAA_4X,"4x MSAA " + id)
		check(board.camera_preset == "gameplay" and board.cutaway_walls,"default camera and cutaway " + id)
		samples.sort()
		var total: float = 0
		for value: float in samples: total += value
		print("DEMO_METRIC ",JSON.stringify({"phase":phase,"level":id,"width":root.size.x,"nodes":nodes,"mesh_nodes":board._world.find_children("*","MeshInstance3D",true,false).size(),"sample_count":samples.size(),"frame_mean_ms":total/samples.size(),"frame_p95_ms":samples[56],"frame_max_ms":samples[-1]}))
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path: String = ProjectSettings.globalize_path("res://../.dev-logs/demo-visual-%s-%s-%d.png" % [phase,id,root.size.x])
			check(root.get_texture().get_image().save_png(path) == OK,"screenshot " + id)
		if args.has("--angles"):
			for view: int in range(5):
				board.set_top_view(view == 4)
				if view < 4 and view > 0: board.rotate_camera(1)
				for frame: int in range(3): await process_frame
				var framed: bool = true
				for point: Vector3 in board._frame_points:
					var projected: Vector2 = board._camera.unproject_position(point)
					if not Rect2(Vector2.ZERO,Vector2(board._viewport.size)).grow(1).has_point(projected): framed = false
				check(framed,"all geometry framed " + id + " view " + str(view))
				check(fingerprint == Rules.fingerprint(state),"view change preserves state " + id)
				if DisplayServer.get_name() != "headless":
					await RenderingServer.frame_post_draw
					var path: String = ProjectSettings.globalize_path("res://../.dev-logs/demo-angle-%s-%d-%d.png" % [id,view,root.size.x])
					check(root.get_texture().get_image().save_png(path) == OK,"angle screenshot " + id)
		board.queue_free()
		await process_frame
	print("DEMO_VISUAL failures=",failures)
	quit(1 if failures else 0)
