# 把所用 Godot 引擎的许可声明写到发布包旁：
# godot --headless --path <工程> --script res://tools/export/dump_engine_licenses.gd -- <输出文件>
extends SceneTree


func _init() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() != 1:
		push_error("用法：-- <输出文件>")
		quit(2)
		return
	var file: FileAccess = FileAccess.open(arguments[0], FileAccess.WRITE)
	if file == null:
		push_error("无法写入 " + arguments[0])
		quit(1)
		return
	file.store_string(EngineLicenses.text())
	file.close()
	quit(0)
