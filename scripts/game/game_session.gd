class_name GameSession
extends RefCounted

const Rules = preload("res://scripts/core/rule_engine.gd")
const MAX_HISTORY: int = 10000

var definition: Dictionary = {}
var state: Dictionary = {}
var history: Array[Dictionary] = []
var commands: Array[Dictionary] = []
var used_hint: bool = false

func configure(data: Dictionary) -> void:
	definition = data.duplicate(true)
	restart()

func perform(command: Dictionary) -> Dictionary:
	if history.size() >= MAX_HISTORY:
		return {"accepted": false, "reason": "history_full", "state": state, "events": [], "completed": state.completed}
	var result: Dictionary = Rules.apply_command(definition, state, command)
	if result.accepted:
		history.append({"state": state.duplicate(true), "key_action": bool(result.get("key_action", result.is_push))})
		commands.append(command.duplicate(true))
		state = result.state
	return result

func undo() -> bool:
	if history.is_empty():
		return false
	var entry: Dictionary = history.pop_back()
	state = entry.state
	commands.pop_back()
	return true

func rewind_key_action() -> bool:
	var target: int = -1
	for index: int in range(history.size() - 1, -1, -1):
		if history[index].key_action:
			target = index
			break
	if target < 0:
		return false
	while history.size() > target:
		undo()
	return true

func restart() -> void:
	used_hint = false
	state = Rules.build_initial_state(definition)
	history.clear()
	commands.clear()
