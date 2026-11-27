extends RefCounted

static func surface_commands() -> Array[Dictionary]:
	var sequence: Array[Dictionary] = [{"type": "glue", "direction": "L"}]
	_moves(sequence, "DDDLLU")
	sequence.append({"type": "spring", "direction": "U"})
	return sequence

static func timed_commands() -> Array[Dictionary]:
	var sequence: Array[Dictionary] = []
	_moves(sequence, "DRRUUU")
	sequence.append({"type": "glue", "direction": "L"})
	_moves(sequence, "DDDLLU")
	sequence.append({"type": "spring", "direction": "U"})
	_moves(sequence, "DRR")
	sequence.append({"type": "climb", "direction": "R"})
	_moves(sequence, "RURR")
	return sequence

static func _moves(sequence: Array[Dictionary], directions: String) -> void:
	for direction: String in directions: sequence.append({"type": "move", "direction": direction})
