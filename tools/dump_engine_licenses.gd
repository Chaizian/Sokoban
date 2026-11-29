extends SceneTree
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1: quit(1); return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null: quit(1); return
	file.store_string(Engine.get_license_text() + "\n\n" + JSON.stringify({"copyright": Engine.get_copyright_info(), "licenses": Engine.get_license_info()}, "  "))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	print("ENGINE_LICENSES: ", error_string(error))
	quit(0 if error == OK else 1)
