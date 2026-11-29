extends "res://tests/test_automatic_mechanisms.gd"
func _initialize() -> void: call_deferred("run_chains")
func run_chains() -> void:
	var data: Dictionary = fixture()
	data.actors[0].position = [2,5,0]
	data.boxes[0].position = [3,3,0]
	var second: Dictionary = data.boxes[0].duplicate(true)
	second.id = "box_2"; second.position = [2,4,0]
	data.boxes.append(second)
	var goal: Dictionary = data.goals[0].duplicate(true)
	goal.id = "goal_2"; goal.position = [8,6,0]
	data.goals.append(goal)
	var spring: Dictionary = feature("s","spring",[1,3,0],"R")
	spring.range = 4
	install(data,[feature("g","glue",[3,2,0],"D","bond"),spring,feature("d","glue",[6,4,0],"U","split")])
	check(Loader.validate(data).ok,"action chain fixture valid")
	var session := GameSession.new()
	session.configure(data)
	var initial: Dictionary = session.state.duplicate(true)
	check(initial.automatic_consumed.is_empty() and initial.glue_groups.is_empty(),"nothing consumed before contact")
	var moved: Dictionary = session.perform({"type":"move","direction":"U"})
	check(moved.accepted and session.state.boxes.box_1==Vector3i(7,3,0) and session.state.boxes.box_2==Vector3i(6,3,0),"push bonds launches then splits")
	check(session.state.automatic_consumed==["d","g"] and session.state.glue_groups.is_empty(),"both one-shot surfaces consumed once")
	check(session.state.action_count==1 and session.state.move_count==1 and session.state.push_count==1,"chain counts one player action")
	check(session.undo() and session.state==initial,"split consumption and chain undo")
	data = fixture()
	data.actors[0].position=[2,5,0]; data.boxes[0].position=[2,4,0]
	install(data,[feature("s","spring",[1,3,0],"R")])
	session.configure(data)
	check(session.perform({"type":"move","direction":"U"}).accepted and session.state.boxes.box_1==Vector3i(4,3,0),"first spring entry")
	for direction: String in ["R","R","R","U","L","L"]: check(session.perform({"type":"move","direction":direction}).accepted,"spring return route")
	check(session.state.boxes.box_1==Vector3i(2,3,0),"reentered spring held by occupied path")
	var relaunched: Dictionary = session.perform({"type":"move","direction":"D"})
	check(relaunched.accepted and session.state.boxes.box_1==Vector3i(4,3,0) and relaunched.events.any(func(e: Dictionary)->bool:return e.type=="box_launched"),"clear path relaunches after reentry")
	session.restart()
	initial=session.state.duplicate(true)
	var random := RandomNumberGenerator.new()
	random.seed=20261128
	var directions: Array[String]=["U","D","L","R"]
	for index: int in range(1000):
		var step: Dictionary=session.perform({"type":"move","direction":directions[random.randi_range(0,3)]})
		check(step.accepted and session.undo() and session.state==initial,"seed 20261128 auto move undo " + str(index))
	print("AUTO_CHAINS checks=",checks," failures=",failures)
	quit(1 if failures else 0)
