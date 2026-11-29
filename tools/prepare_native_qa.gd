extends SceneTree
## 只改隔离副本：release模板不执行外部--script，故另建QA主场景。
func _initialize() -> void:
	var source: String = FileAccess.get_file_as_string("res://tests/packed_build_smoke.gd")
	if not source.begins_with("extends SceneTree"): quit(1); return
	source = source.replace("extends SceneTree", "extends Node")
	source += "\nvar root: Window\nvar process_frame: Signal\nsignal node_added(node: Node)\nfunc _ready() -> void:\n\troot = get_tree().root\n\tprocess_frame = get_tree().process_frame\n\tget_tree().node_added.connect(func(node: Node) -> void: node_added.emit(node))\n\t_initialize()\nfunc create_timer(seconds: float) -> SceneTreeTimer:\n\treturn get_tree().create_timer(seconds)\nfunc quit(code: int = 0) -> void:\n\tget_tree().quit(code)\n"
	var script_file := FileAccess.open("res://scripts/qa_build.gd", FileAccess.WRITE)
	if script_file == null: quit(1); return
	script_file.store_string(source)
	script_file.close()
	var scene_file := FileAccess.open("res://scenes/qa_build.tscn", FileAccess.WRITE)
	if scene_file == null: quit(1); return
	scene_file.store_string('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://scripts/qa_build.gd" id="1"]\n[node name="NativeBuildQA" type="Node"]\nscript = ExtResource("1")\n')
	scene_file.close()
	var config := ConfigFile.new()
	if config.load("res://project.godot") != OK: quit(1); return
	config.set_value("application", "run/main_scene", "res://scenes/qa_build.tscn")
	quit(0 if config.save("res://project.godot") == OK else 1)
