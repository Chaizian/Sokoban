extends SceneTree
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
const Background = preload("res://scripts/services/background_session_save.gd")
class CountingStore extends "res://scripts/services/campaign_store.gd":
	var replay_calls: int = 0
	func _replay(data: Dictionary, completed: bool) -> Dictionary:
		replay_calls += 1
		return super._replay(data,completed)
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("RESUME_SUMMARY FAIL: ",label)
func _initialize() -> void:
	var directory: String = "user://resume_summary_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var store := CountingStore.new(directory)
	check(store.load_all().ok,"fresh load")
	var session := Session.new()
	session.configure(store.entries[0].definition)
	for move: int in range(1000):
		if not session.perform({"type":"move","direction":"U" if move%2==0 else "D"}).accepted: check(false,"fixture move"); quit(1); return
	check(store.save_session(0,session).ok,"save long resume")
	var first: Dictionary = store.resume_summary()
	check(first.ok and first.index==0 and not first.has("session"),"metadata without mutable session")
	var count: int = store.replay_calls
	first.ok = false
	check(store.has_resume() and store.resume_summary().ok and store.replay_calls==count,"hot menu queries reuse proof and isolate returned dictionary")
	var recovered: Dictionary = store.restore_session()
	check(recovered.ok and recovered.session.history.size()==1000 and Rules.fingerprint(recovered.session.state)==Rules.fingerprint(session.state),"real restore still complete")
	check(store.replay_calls==count+1,"real restore does not use metadata as state")
	recovered.session.undo()
	check(store.has_resume(),"mutating returned session does not alter stored resume proof")
	var valid: Dictionary = store._resume.duplicate(true)
	store._resume.commands[0] = {"type":"move","direction":"invalid"}
	count = store.replay_calls
	check(not store.has_resume() and store.replay_calls==count+1,"earlier command mutation invalidates same length cache")
	count = store.replay_calls
	check(not store.has_resume() and store.replay_calls==count,"invalid result also cached")
	check(store.resume_summary().error==store.restore_session().error,"summary and actual restore report same invalid history")
	store._resume = valid.duplicate(true)
	check(store.has_resume(),"restoring valid data revalidates")
	store._resume.move_count += 1
	check(not store.has_resume(),"counter tampering invalidates")
	store._resume = valid.duplicate(true)
	var title: String = store.entries[0].definition.title
	store.entries[0].definition.title = "changed content"
	check(store.has_resume(),"display title does not invalidate gameplay content identity")
	store.entries[0].definition.title = title
	var original_kind: String = store.entries[0].definition.maps[0].voxels[0].kind
	store.entries[0].definition.maps[0].voxels[0].kind = "wall" if original_kind != "wall" else "stone"
	check(not store.has_resume(),"changed gameplay content invalidates unchanged resume")
	store.entries[0].definition.maps[0].voxels[0].kind = original_kind
	check(store.has_resume(),"restored level content revalidates")
	var swapped: Dictionary = store.entries[0]
	store.entries[0] = store.entries[1]
	store.entries[1] = swapped
	check(store.resume_summary().ok and store.resume_summary().index==1,"catalog index change invalidates metadata")
	store.entries[1] = store.entries[0]
	store.entries[0] = swapped
	check(store.resume_summary().index==0,"catalog order restored")
	var background := Background.new(store)
	check(session.perform({"type":"move","direction":"U"}).accepted and background.submit(0,session).ok,"submit changed resume behind cached proof")
	count = store.replay_calls
	check(store.resume_summary().ok and store._resume.commands.size()==1001 and store.replay_calls==count+1,"summary waits join and revalidates new snapshot")
	check(Rules.fingerprint(store.restore_session().session.state)==Rules.fingerprint(session.state),"joined snapshot restores exact live state")
	var reader := CountingStore.new(directory)
	check(reader.load_all().ok and reader.replay_calls==1,"load validates once")
	count = reader.replay_calls
	check(reader.has_resume() and reader.resume_summary().index==0 and reader.replay_calls==count,"startup menu avoids second full replay")
	check(reader.clear_resume().ok and not reader.has_resume(),"clearing slot invalidates old proof")
	check(reader.load_all().ok and not reader.has_resume(),"reload empty slot remains empty")
	print("RESUME_SUMMARY checks=",checks," failures=",failures)
	quit(1 if failures else 0)
