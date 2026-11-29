extends SceneTree
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func check(ok: bool, label: String) -> void:
	if not ok: failures+=1; printerr("SAVE_SCALING FAIL: ",label)
func _initialize() -> void:
	var store := Store.new("user://save_scaling_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec()))
	check(store.load_all().ok,"load catalog")
	var session := Session.new()
	session.configure(store.entries[0].definition)
	var sample: Array = []
	for total: int in [100,300,600]:
		while session.commands.size()<total:
			check(session.perform({"type":"move","direction":"U" if session.commands.size()%2==0 else "D"}).accepted,"walk loop")
		var times: Array = []
		for repeat: int in range(3):
			var start: int = Time.get_ticks_usec()
			check(store.save_session(0,session).ok,"save")
			times.append((Time.get_ticks_usec()-start)/1000.0)
		sample.append({"moves":total,"save_ms":times})
	var good: String = Rules.fingerprint(session.state)
	session.state.move_count+=1
	check(not store.save_session(0,session).ok,"forged state rejected")
	session.state.move_count-=1
	check(store.save_session(0,session).ok,"valid cache after rejection")
	check(session.undo() and store.save_session(0,session).ok,"undo saves")
	var branched: bool = false
	for direction: String in ["U","L","R"]:
		if session.perform({"type":"move","direction":direction}).accepted:
			branched=true
			break
	check(branched and store.save_session(0,session).ok,"different undo branch saves")
	good=Rules.fingerprint(session.state)
	var first: Dictionary = session.commands[0].duplicate(true)
	session.commands[0]={"type":"move","direction":"invalid"}
	check(not store.save_session(0,session).ok,"mutated earlier command rejects")
	session.commands[0]=first
	check(store.save_session(0,session).ok,"valid history recovers from rejection")
	var reader := Store.new(store._directory)
	check(reader.load_all().ok,"fresh service loads")
	var restored: Dictionary = reader.restore_session()
	check(restored.ok and Rules.fingerprint(restored.session.state)==good and restored.session.history.size()==600,"disk restore validates full history")
	if OS.get_cmdline_user_args().has("--profile"):
		var start: int = Time.get_ticks_usec()
		store._matches(0,session)
		print("PHASE matches_ms=",(Time.get_ticks_usec()-start)/1000.0)
		start=Time.get_ticks_usec()
		var data: Dictionary = store._session_data(0,session)
		print("PHASE snapshot_ms=",(Time.get_ticks_usec()-start)/1000.0)
		start=Time.get_ticks_usec()
		store._verify_save_incrementally(0,data)
		print("PHASE verify_ms=",(Time.get_ticks_usec()-start)/1000.0)
		start=Time.get_ticks_usec()
		store._write("resume",data)
		print("PHASE write_ms=",(Time.get_ticks_usec()-start)/1000.0)
	print("SAVE_SCALING ",JSON.stringify(sample)," failures=",failures)
	quit(1 if failures else 0)
