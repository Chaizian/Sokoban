extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Doc = preload("res://scripts/editor/editor_document.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Store = preload("res://scripts/services/campaign_store.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("C05 FAIL: ",label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var directory: String = "user://c05_test_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
	var store := Store.new(directory)
	check(store.load_all().ok and store.entries.size()==17,"seventeen definitions load")
	check(store.chapter_indices("c05")==[12,13,14,15,16],"chapter ordering")
	var types: Dictionary = {}
	for n: int in range(1,6):
		var id: String = "c05_%02d" % n
		var loaded: Dictionary = Loader.load_file("res://data/levels/"+id+".json")
		check(loaded.ok,"load "+id)
		if not loaded.ok: print(loaded); continue
		var definition: Dictionary = loaded.definition
		var session := Session.new()
		session.configure(definition)
		var initial: String = Rules.fingerprint(session.state)
		var source: String = Codec.canonical(definition)
		var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/chapter05/"+id+"-witness.json"))
		var fingerprints: Array[String] = [initial]
		for command: Dictionary in report.commands:
			var result: Dictionary = session.perform(command)
			check(result.accepted,id+" command "+str(session.commands.size()))
			if not result.accepted: print(result); break
			fingerprints.append(Rules.fingerprint(session.state))
			for event: Dictionary in result.get("events",[]): types[event.type]=true
			if session.commands.size()==report.commands.size()/2:
				check(store.save_session(n+11,session).ok,"save actual midgame "+id)
				var reader := Store.new(directory)
				check(reader.load_all().ok,"fresh service reload "+id)
				var restored: Dictionary = reader.restore_session()
				check(restored.ok and Rules.fingerprint(restored.session.state)==Rules.fingerprint(session.state) and restored.session.history.size()==session.history.size(),"resume full state/history "+id)

		check(session.state.completed and not session.state.failed,"complete "+id)
		print(id," actions=",session.state.action_count," moves=",session.state.move_count," pushes=",session.state.push_count)
		var final: String = Rules.fingerprint(session.state)
		for i: int in range(fingerprints.size()-2,-1,-1):
			check(session.undo() and Rules.fingerprint(session.state)==fingerprints[i],"full undo "+id+str(i))
		check(session.history.is_empty() and initial==Rules.fingerprint(session.state),"initial restored "+id)
		for command: Dictionary in report.commands: check(session.perform(command).accepted,"replay "+id)
		check(final==Rules.fingerprint(session.state),"deterministic "+id)
		check(store.record_complete(n+11,session).ok,"persist completion "+id)
		check(store.is_unlocked(n+12) if n<5 else store.first_unfinished()==0,"next unlock/fresh earlier chapters "+id)
		var doc := Doc.new()
		check(doc.load_definition(definition).ok,"editor load "+id)
		var exported: Dictionary = doc.export_definition()
		check(Loader.validate(exported).ok and Codec.canonical(exported)==source,"editor exact roundtrip "+id)
		session.restart()
		check(Rules.fingerprint(session.state)==initial and session.history.is_empty(),"restart "+id)
		check(Codec.canonical(definition)==source,"source immutable "+id)
	check(store.is_chapter_end(16) and not store.is_unlocked(17),"final boundary")
	check(types.has("voxel_cooled") and types.has("voxel_frozen") and types.has("box_bonded") and types.has("entity_teleported"),"active cross-mechanism witness coverage")
	print("C05_EVENTS ",types.keys())
	print("CHAPTER05 checks=",checks," failures=",failures)
	quit(1 if failures else 0)
