extends SceneTree
const Loader = preload("res://scripts/core/level_loader.gd")
const Rules = preload("res://scripts/core/rule_engine.gd")
var failures: int = 0
func check(ok: bool, label: String) -> void:
	if not ok: failures += 1; print("FAIL: " + label)
func _initialize() -> void:
	var doc = load("res://scripts/editor/editor_document.gd").new()
	doc.new_level(9, 7, false, false, false)
	check(doc.place(Vector3i(4,3,0),"metal_box").ok,"metal brush")
	check(doc.place(Vector3i(5,3,0),"magnet_attract").ok,"attract brush")
	check(doc.place(Vector3i(6,3,0),"magnet_repel").ok,"repel brush")
	check(doc.definition.required_features.back()=="magnetic_tools","cap suffix")
	check(doc.definition.features.size()==2,"features")
	check(doc.undo(),"undo")
	check(doc.redo(),"redo")
	print("MAGNET_EDITOR failures: ",failures)
	quit(1 if failures else 0)
