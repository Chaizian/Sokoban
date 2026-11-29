extends SceneTree
## 仅由隔离构建工具调用，不安装全局模板或改动原工程预设。
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not FileAccess.file_exists(args[0]): quit(1); return
	var config := ConfigFile.new()
	if config.load("res://export_presets.cfg") != OK or config.get_value("preset.0", "platform", "") != "Windows Desktop": quit(1); return
	config.set_value("preset.0", "advanced_options", true)
	config.set_value("preset.0.options", "custom_template/release", args[0])
	config.set_value("preset.0.options", "debug/export_console_wrapper", 0)
	var error: Error = config.save("res://export_presets.cfg")
	print("ISOLATED_WINDOWS_CONFIG: ", error_string(error))
	quit(0 if error == OK else 1)
