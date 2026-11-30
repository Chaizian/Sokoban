extends SceneTree
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Saver = preload("res://scripts/services/background_session_save.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)
func run() -> void:
	var store := Store.new("user://handoff_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()], "res://tests/fixtures/catalog_chapter01.json")
	check(store.load_all().ok, "isolated load")
	var live := Session.new()
	live.configure(store.entries[0].definition)
	for i: int in range(1000):
		if not live.perform({"type":"move","direction":"U" if i%2==0 else "D"}).accepted:
			check(false, "legal loop"); quit(1); return
	var saver := Saver.new(store)
	check(saver.submit(0, live).ok, "start")
	check(store._save_replay == null, "owner relinquishes during worker lifetime")
	check(saver.finish().ok, "join")
	check(store._save_replay != null and saver._worker._save_replay == null, "joined cache exclusively owned by owner")
	var cache: RefCounted = store._save_replay
	check(cache != live, "cache is not live session")
	var started: int = Time.get_ticks_usec()
	check(store.save_session(0, live).ok, "same history sync save")
	print("HANDOFF_SAMPLE moves=1000 sync_ms=", (Time.get_ticks_usec()-started)/1000.0)
	check(store._save_replay == cache, "same history does not rebuild cache")
	cache = null
	for direction: String in ["U", "D"]:
		check(live.perform({"type":"move","direction":direction}).accepted, "append")
		check(saver.submit(0, live).ok, "restart worker")
		check(store._save_replay == null, "owner empty while worker runs")
		check(saver.finish().ok, "append join")
		check(saver._worker._save_replay == null, "worker empty after join")
	check(live.undo() and live.undo(), "undo")
	check(store.save_session(0, live).ok, "sync undo")
	check(live.perform({"type":"move","direction":"L"}).accepted, "fork")
	check(saver.submit(0, live).ok and saver.finish().ok, "fork handoff")
	check(store.save_session(0, live).ok, "fork sync")
	live.commands.append({"type":"move","direction":"BAD"})
	check(not store.save_session(0, live).ok, "bad command rejected")
	live.commands.pop_back()
	live.state.move_count += 1
	check(not store.save_session(0, live).ok, "state mismatch rejected")
	live.state.move_count -= 1
	check(store.save_session(0, live).ok, "retry after invalid snapshot")
	var next := Session.new()
	next.configure(store.entries[1].definition)
	check(not store.save_session(0, next).ok, "wrong identity rejected")
	check(saver.submit(1, next).ok and saver.finish().ok, "level switch")
	check(store.save_session(1, next).ok, "new identity sync")
	live.restart()
	check(store.save_session(0, live).ok, "restart empty")
	saver.acknowledge_sync_save()
	check(store._save_replay == null and saver._worker._save_replay == null, "empty history releases both caches")
	print("SaveCacheHandoff: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
