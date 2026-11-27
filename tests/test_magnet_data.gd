extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func check(ok: bool, label: String) -> void:
	if not ok: failures += 1; print("FAIL: " + label)
func _initialize() -> void:
	var data: Dictionary = Loader.load_file("res://data/demos/magnet_demo.json").definition
	check(Loader.parse_text(JSON.stringify(data)).ok,"roundtrip")
	for kind: String in ["range","mode","material","cap"]:
		var invalid: Dictionary = data.duplicate(true)
		match kind:
			"range": invalid.features[0]["range"] = 3
			"mode": invalid.features[0].mode = "wrong"
			"material": invalid.boxes[0].material = "wrong"
			"cap": invalid.required_features.erase("magnetic_tools")
		check(not Loader.validate(invalid).ok,"reject " + kind)
	print("MAGNET_DATA failures: ",failures)
	quit(1 if failures else 0)
