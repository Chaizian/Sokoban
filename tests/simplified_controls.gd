extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Controls = preload("res://scripts/ui/context_controls.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Harness.isolate_window(self)
	create_timer(30).timeout.connect(func() -> void: quit(2))
	var app: Control = App.instantiate()
	app.save_directory = ProjectSettings.globalize_path("res://../.dev-logs/simple_input_%d" % Time.get_ticks_usec())
	root.add_child(app)
	await process_frame
	app._open_height_demo()
	await process_frame
	var page: Control = app._game
	var initial: String = Rules.fingerprint(page._session.state)
	await Harness.press(self, KEY_RIGHT)
	check(page._session.state.actors.actor_1 == Vector3i(1, 3, 0) and page._session.state.boxes.box_1 == Vector3i(2, 3, 0), "direction pushes instead of climbing crate")
	await Harness.press(self, KEY_Z)
	check(Rules.fingerprint(page._session.state) == initial, "push undo returns exact state")
	await Harness.press(self, KEY_E)
	check(page._session.state.actors.actor_1 == Vector3i(1, 3, 1), "E climbs sole nearby crate without modifier")
	var boxes: Dictionary = page._session.state.boxes.duplicate(true)
	await Harness.press(self, KEY_UP)
	check(page._session.state.actors.actor_1 == Vector3i(1, 2, 2), "direction auto-climbs single terrain step")
	check(page._session.state.boxes == boxes, "climbing never raises crates")
	var before: String = Rules.fingerprint(page._session.state)
	for code: Key in [KEY_SPACE, KEY_SHIFT, KEY_ALT]: await Harness.press(self, code)
	check(Rules.fingerprint(page._session.state) == before, "obsolete modifier keys do not act")
	# 多目标不能凭上次朝向误执行；显式E进入方向选择，不消耗回合。
	page._session.restart()
	page._session.state.actors.actor_1 = Vector3i(1, 3, 0)
	page._session.state.boxes.box_1 = Vector3i(2, 3, 0)
	page._session.state.boxes.box_2 = Vector3i(1, 4, 0)
	page._refresh()
	before = Rules.fingerprint(page._session.state)
	await Harness.press(self, KEY_E)
	check(page._modal == "choose" and Rules.fingerprint(page._session.state) == before, "ambiguous nearby targets require explicit choice")
	await Harness.press(self, KEY_E)
	check(Rules.fingerprint(page._session.state) == before, "confirm without selected target cannot act")
	await Harness.press(self, KEY_ESCAPE)
	check(page._modal == "" and Rules.fingerprint(page._session.state) == before, "cancel target choice is read only")
	await Harness.press(self, KEY_E)
	await Harness.press(self, KEY_DOWN)
	await Harness.press(self, KEY_E)
	check(page._session.state.actors.actor_1 == Vector3i(1, 4, 1), "direction selection reaches intended target without modifier")
	print("SIMPLE_CONTROLS: %d checks, %d failures" % [checks, failures])
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SIMPLE INPUT FAIL: " + message)
