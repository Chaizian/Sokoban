extends SceneTree
const App = preload("res://scenes/main.tscn")
const Harness = preload("res://tests/ui_harness.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Goals = preload("res://scripts/core/goal_rules.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("RESULT_FEEDBACK FAIL: ",label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	create_timer(100).timeout.connect(func() -> void: quit(2))
	Harness.isolate_window(self)
	root.size = Vector2i(960,540)
	var app: Control = App.instantiate()
	app.save_directory = "res://../.dev-logs/result_feedback_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	app._open_level(0)
	await process_frame
	var page: Control = app._game
	var reference := Session.new()
	reference.configure(page._session.definition)
	var reports: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter01/solver-report.json"))
	var arrival_seen: bool = false
	for direction: String in str(reports.c01_01.solution).to_upper():
		var before: String = Rules.fingerprint(reference.state)
		var matched_before: int = Goals.matched_count(reference.definition,reference.state)
		check(reference.perform({"type":"move","direction":direction}).accepted,"witness accepted")
		await Harness.command(self,page,{"type":"move","direction":direction})
		check(Rules.fingerprint(page._session.state)==Rules.fingerprint(reference.state),"feedback preserves rule result")
		var matched_after: int = Goals.matched_count(reference.definition,reference.state)
		if matched_after>matched_before and not reference.state.completed:
			arrival_seen = true
			check(page._sound.last_kind=="goal","partial goal arrival has distinct sound")
			check(page._status.text.contains("归位") and page._status.text.contains("%d/%d" % [matched_after,reference.definition.goals.size()]),"goal arrival explains actual progress")
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/onboarding-goal-feedback.png"))
			await Harness.press(self,KEY_Z)
			check(Rules.fingerprint(page._session.state)==before and page._sound.last_kind=="undo","undo restores full state with undo sound")
			await Harness.command(self,page,{"type":"move","direction":direction})
			check(page._sound.last_kind=="goal" and Rules.fingerprint(page._session.state)==Rules.fingerprint(reference.state),"re-entering goal emits one valid feedback")
	check(arrival_seen,"non-final goal exercised")
	check(page._session.state.completed and page._sound.last_kind=="completed","final victory keeps distinct higher priority feedback")
	check(app._store.save_settings({"free_select":true}).ok,"unlock isolated mechanism fixtures")
	var mechanism_reports: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter03/witnesses.json"))
	var seen: Dictionary = {}
	var keywords: Dictionary = {"box_bonded":"粘合","box_released":"解除","box_launched":"弹簧","entity_teleported":"传送"}
	for index: int in [6,7]:
		app._open_level(index)
		await process_frame
		page = app._game
		reference = Session.new()
		reference.configure(page._session.definition)
		for command: Dictionary in mechanism_reports[reference.definition.id].commands:
			var result: Dictionary = reference.perform(command)
			check(result.accepted,"mechanism reference accepted")
			await Harness.command(self,page,command)
			check(Rules.fingerprint(page._session.state)==Rules.fingerprint(reference.state),"mechanism explanation preserves transaction")
			if reference.state.completed: continue
			var triggered: bool = false
			var explained: bool = false
			for event: Dictionary in result.events:
				if not keywords.has(event.type): continue
				triggered = true
				if page._status.text.contains(keywords[event.type]):
					explained = true
					if not seen.has(event.type):
						seen[event.type] = true
						await RenderingServer.frame_post_draw
						root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../.dev-logs/onboarding-"+str(event.type)+".png"))
			if triggered: check(explained,"committed mechanism replaces generic completed message")
	check(seen.has("box_bonded") and seen.has("box_released") and seen.has("box_launched") and seen.has("entity_teleported"),"spring portal bond split all exercised with visible explanations")
	app.queue_free()
	await process_frame
	print("RESULT_FEEDBACK checks=",checks," failures=",failures)
	quit(1 if failures else 0)
