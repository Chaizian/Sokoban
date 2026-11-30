extends SceneTree
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BOXWORLD FAIL: ",label)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var directory: String = "user://boxworld_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var store := Store.new(directory,"res://data/levels/boxworld_catalog.json")
	var loaded: Dictionary = store.load_all()
	if not loaded.ok: printerr(loaded)
	check(loaded.ok and store.entries.size()==100,"100 maps validate through public loader")
	var witnesses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/boxworld/witnesses.json"))
	check(witnesses.size()==100,"100 complete command witnesses")
	var moves: int = 0
	for index: int in range(store.entries.size()):
		var entry: Dictionary = store.entries[index]
		check(entry.id=="boxworld_%03d" % (index+1) and entry.chapter_number==index+1,"original ordering")
		check(store.is_unlocked(index),"classic free selection")
		if not witnesses.has(entry.id): continue
		var state: Dictionary = Rules.build_initial_state(entry.definition)
		for direction: String in str(witnesses[entry.id]).to_upper():
			var result: Dictionary = Rules.apply_command(entry.definition,state,{"type":"move","direction":direction})
			if not result.accepted:
				check(false,"illegal witness "+entry.id+" step "+str(state.move_count)+" "+str(result.get("reason")))
				break
			state = result.state
			moves += 1
		check(state.completed,"public rules complete "+entry.id)
		print("BOXWORLD_REPLAY ",entry.id," completed=",state.completed)
	check(store.is_chapter_end(99) and not store.is_unlocked(100),"last-level boundary")
	print("BOXWORLD checks=",checks," failures=",failures," moves=",moves," witnesses=",witnesses.size())
	quit(1 if failures else 0)
