extends SceneTree
const Feedback = preload("res://scripts/ui/action_feedback.gd")
const App = preload("res://scenes/main.tscn")
const Store = preload("res://scripts/services/campaign_store.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for kind: String in Feedback.NOTES:
		var clip: AudioStreamWAV = Feedback.build_clip(kind)
		var peak: int = 0
		for index: int in range(0, clip.data.size(), 2): peak = maxi(peak, absi(clip.data.decode_s16(index)))
		check(clip.mix_rate == 22050 and clip.data.size() > 1000 and peak > 0 and peak < 6000, "finite bounded PCM " + kind)
	check(Feedback.result_kind({"accepted": false, "events": [{"type": "completed"}]}) == "", "rejected actions silent")
	check(Feedback.result_kind({"accepted": true, "events": [{"type": "box_pushed"}, {"type": "completed"}]}) == "completed", "victory priority over push")
	check(Feedback.result_kind({"accepted": true, "events": [{"type": "completed"}, {"type": "failed"}]}) == "failed", "failure takes priority")
	var app: Control = App.instantiate()
	var directory: String = ProjectSettings.globalize_path("res://../.dev-logs/feedback_%d" % Time.get_ticks_usec())
	app.save_directory = directory
	root.add_child(app)
	await process_frame
	app._save_setting("master_volume", 0.0)
	check(AudioServer.is_bus_mute(0), "zero volume mutes master")
	app._save_setting("master_volume", 0.5)
	check(not AudioServer.is_bus_mute(0) and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.25)), "volume uses squared gain in dB")
	var other := Store.new(directory)
	check(other.load_all().ok and other.settings.master_volume == 0.5, "volume persists across store reload")
	app._show_settings("menu")
	var volumes: Array[Node] = app._screen.find_children("*", "SpinBox", true, false)
	check(volumes.size() == 1 and volumes[0].value == 50, "settings volume widget reflects persisted value")
	if not volumes.is_empty(): volumes[0].value = 25
	check(app._store.settings.master_volume == 0.25 and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.0625)), "settings widget updates live master gain")
	other = Store.new(directory)
	check(other.load_all().ok and other.settings.master_volume == 0.25, "widget adjustment persists on disk")
	app._open_height_demo("spring_demo")
	await process_frame
	var page: Control = app._game
	check(AudioServer.get_bus_index(&"SFX") >= 0 and page._sound.bus == &"SFX", "game sounds route through SFX to master")
	page._interact()
	check(page._sound.last_kind.is_empty(), "preview emits no action sound")
	page._modal_primary()
	check(page._sound.last_kind == "spring", "committed spring emits feedback")
	page._undo()
	check(page._sound.last_kind == "undo", "undo emits distinct feedback")
	Feedback.set_master(1.0)
	app.queue_free()
	await process_frame
	print("ACTION_FEEDBACK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FEEDBACK FAIL: " + message)
