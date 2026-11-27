extends SceneTree

var failed: int = 0
var page: Control

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: PackedScene = load("res://scenes/game_page.tscn") as PackedScene
	if scene == null:
		printerr("UI FAIL: scene did not load")
		quit(1)
		return
	page = scene.instantiate() as Control
	root.add_child(page)
	await process_frame
	await process_frame
	check(_has_text("总动作 0   /   移动 0   /   推动 0"), "initial counters")
	await _press(KEY_UP)
	check(_has_text("总动作 1   /   移动 1   /   推动 0"), "keyboard walk updates HUD")
	await _press(KEY_ESCAPE)
	check(_has_text("作业已暂停"), "pause visible")
	await _press(KEY_RIGHT)
	check(not _has_text("货物归位，作业完成"), "pause blocks gameplay keys")
	await _press(KEY_ESCAPE)
	await _press(KEY_R)
	check(_has_text("重新开始本关？"), "restart confirmation")
	await _press(KEY_ESCAPE)
	check(_has_text("总动作 1   /   移动 1   /   推动 0"), "cancel restart retains position/counters")
	await _press(KEY_Z)
	for direction: String in "DRUUURRRUURURDDDD":
		var keys: Dictionary = {"U": KEY_UP, "D": KEY_DOWN, "L": KEY_LEFT, "R": KEY_RIGHT}
		await _press(keys[direction])
	check(_has_text("货物归位，作业完成"), "keyboard sequence shows completion")
	await _press(KEY_Z)
	check(not _has_text("货物归位，作业完成") and _has_text("总动作 16   /   移动 16   /   推动 8"), "undo completion restores play")
	await _press(KEY_R)
	await _press(KEY_ENTER)
	check(_has_text("总动作 0   /   移动 0   /   推动 0"), "confirmed restart resets")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var filename: String = "v1-preview-min.png" if OS.get_cmdline_user_args().has("--minimum") else "v1-preview.png"
		var output: String = ProjectSettings.globalize_path("res://../.dev-logs/" + filename)
		root.get_texture().get_image().save_png(output)
	print("UI_SMOKE: %d failures; synthetic keyboard via actual scene" % failed)
	page.queue_free()
	await process_frame
	quit(1 if failed > 0 else 0)

func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame

func _has_text(text: String) -> bool:
	for node: Node in page.find_children("*", "Label", true, false):
		var label := node as Label
		if label.is_visible_in_tree() and label.text == text:
			return true
	return false

func check(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		printerr("UI FAIL: ", label)
