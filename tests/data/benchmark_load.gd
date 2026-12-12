## #75：显式执行的完整校验基准；命令行 -- <内容目录>，四次均重新装载。
extends SceneTree


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() != 1:
		push_error("用法：--headless --path . -s tests/data/benchmark_load.gd -- <内容目录>")
		quit(2)
		return
	for run: int in 4:
		Diagnostics.clear()
		var data: GameData = GameData.load_from(arguments[0], [], WallClockLoadProfile.new())
		if data == null:
			push_error("完整内容校验失败")
			quit(1)
			return
		for record: Dictionary in Diagnostics.history():
			if record.code == &"data.load_profile":
				print(
					JSON.stringify(
						{"run": run, "version": data.data_version(), "profile": record.data}
					)
				)
	quit()
