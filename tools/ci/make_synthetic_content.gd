# gdlint: disable=max-returns
# #136：唯一夹具来源为SyntheticData；仅离线生成CI包，不进入正式导出。
extends SceneTree


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--output":
		_fail("缺少 --output 参数")
		return
	var output: String = args[1]
	if DirAccess.dir_exists_absolute(output):
		var current: DirAccess = DirAccess.open(output)
		if current == null:
			_fail("合成内容输出目录无法读取")
			return
		current.include_hidden = true
		if not current.get_directories().is_empty():
			_fail("合成内容输出目录必须不存在、为空或仅含.gitkeep")
			return
		for filename: String in current.get_files():
			if filename != ".gitkeep":
				_fail("拒绝覆盖已有内容")
				return
		if FileAccess.file_exists(output.path_join(".gitkeep")):
			if DirAccess.remove_absolute(output.path_join(".gitkeep")) != OK:
				_fail("无法移除占位文件.gitkeep")
				return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		_fail("无法创建合成输出目录")
		return
	var source: String = SyntheticData.write_package()
	var parser: JSON = JSON.new()
	if parser.parse(FileAccess.get_file_as_string(source.path_join("manifest.json"))) != OK:
		_fail("合成夹具清单无法解析")
		return
	var manifest: Dictionary = parser.data
	var files: Array = manifest.files
	for row: Dictionary in files:
		var relative: String = row.path
		var target: String = output.path_join(relative)
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		if DirAccess.copy_absolute(source.path_join(relative), target) != OK:
			_fail("合成夹具复制失败")
			return
	# 正式组合根的StoryCatalog要求索引；空合成剧情可进入开始菜单。
	var event_path: String = output.path_join("events/index.json")
	DirAccess.make_dir_recursive_absolute(event_path.get_base_dir())
	var events: FileAccess = FileAccess.open(event_path, FileAccess.WRITE)
	if events == null:
		_fail("无法写入合成剧情索引")
		return
	events.store_string(JSON.stringify({"scripts": []}))
	events.close()
	files.append({"path": "events/index.json", "sha256": FileAccess.get_sha256(event_path)})
	manifest.synthetic = true
	var file: FileAccess = FileAccess.open(output.path_join("manifest.json"), FileAccess.WRITE)
	if file == null:
		_fail("无法写入合成清单")
		return
	file.store_string(JSON.stringify(manifest))
	file.close()
	var data: GameData = GameData.load_from(output)
	if data == null or StoryCatalog.load_from(output, data) == null:
		_fail("合成内容未通过正式加载器")
		return
	print("NK2_SYNTHETIC_CONTENT_READY")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
