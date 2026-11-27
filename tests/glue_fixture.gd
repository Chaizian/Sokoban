extends RefCounted

static func commands() -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	_moves(output, "DRRUUU")
	output.append({"type": "glue", "direction": "L"})
	_moves(output, "DDDLLU")
	output.append({"type": "spring", "direction": "U"})
	_moves(output, "DRR")
	output.append({"type": "climb", "direction": "R"})
	_moves(output, "RU")
	output.append({"type": "climb", "direction": "U"})
	_moves(output, "U")
	output.append({"type": "glue", "direction": "R"})
	_moves(output, "DDRR")
	return output

static func _moves(output: Array[Dictionary], directions: String) -> void:
	for direction: String in directions: output.append({"type": "move", "direction": direction})
