extends SceneTree

# 工程自带的独立检查入口；不依赖外部Skill目录。
func _initialize() -> void:
	var broken: int = 0
	var files: PackedStringArray = _scripts("res://")
	for path: String in files:
		if path == get_script().resource_path:
			continue
		var script: Script = load(path) as Script
		if script == null or not script.can_instantiate():
			broken += 1
			printerr("BROKEN ", path)
	print("COMPILE: %d scripts, %d broken" % [files.size(), broken])
	quit(1 if broken > 0 else 0)

func _scripts(directory: String) -> PackedStringArray:
	var result := PackedStringArray()
	if FileAccess.file_exists(directory.path_join(".gdignore")):
		return result
	for file: String in DirAccess.get_files_at(directory):
		if file.get_extension() == "gd":
			result.append(directory.path_join(file))
	for child: String in DirAccess.get_directories_at(directory):
		if not child.begins_with("."):
			result.append_array(_scripts(directory.path_join(child)))
	return result
