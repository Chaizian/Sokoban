extends RefCounted
## 合成输入测试不消费操作系统焦点事件；生产失焦暂停由专项显式触发验证。
const GamePage = preload("res://scripts/ui/game_page.gd")

static func press(tree: SceneTree, code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await tree.process_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	Input.parse_input_event(event)
	await tree.process_frame

static func screen_key(page: Control, direction: String) -> Key:
	var keys: Dictionary = {"U": KEY_UP, "D": KEY_DOWN, "L": KEY_LEFT, "R": KEY_RIGHT}
	for screen: String in keys:
		if page._board.screen_direction(screen) == direction: return keys[screen]
	return KEY_NONE

static func interact(tree: SceneTree, page: Control, direction: String) -> void:
	await press(tree, KEY_E)
	if page._modal == "choose":
		await press(tree, screen_key(page, direction))
		await press(tree, KEY_E)

static func command(tree: SceneTree, page: Control, action: Dictionary) -> void:
	if action.type == "operate":
		await press(tree, KEY_E)
	elif action.type == "power_push":
		page._execute_interaction(action)
	elif action.type == "move":
		await press(tree, screen_key(page, action.direction))
	else:
		await interact(tree, page, action.direction)
	if page._modal in ["bomb", "action"]: await press(tree, KEY_ENTER if page._session.definition.required_features.has("explicit_controls") else KEY_E)

static func isolate_window(tree: SceneTree) -> void:
	tree.root.unfocusable = true
	tree.node_added.connect(func(node: Node) -> void:
		if node is GamePage:
			node.ready.connect(func() -> void:
				var callback := Callable(node, "_on_focus_exited")
				if tree.root.focus_exited.is_connected(callback):
					tree.root.focus_exited.disconnect(callback), CONNECT_ONE_SHOT))
