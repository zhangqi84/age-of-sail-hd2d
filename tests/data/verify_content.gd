# 本地 M2 内容包验收；只读生成物，不启动原版，不进入无原件 CI。
# Godot --headless --path <repo> --script tests/data/verify_content.gd -- <data目录>
extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() != 1:
		printerr("请传入生成内容包的data目录")
		quit(1)
		return
	var directory: String = arguments[0]
	var data: GameData = GameData.load_from(directory)
	if data == null:
		printerr("完整内容清单校验失败")
		quit(1)
		return
	var manifest: Dictionary = JSON.parse_string(
		PackFiles.read_text(directory.path_join("manifest.json"))
	)
	var png_count: int = 0
	var ogg_count: int = 0
	var sfx_count: int = 0
	for entry: Dictionary in manifest["files"]:
		var relative: String = entry["path"]
		var path: String = directory.path_join(relative)
		if relative.ends_with(".png"):
			var picture: Image = Image.new()
			if picture.load(path) != OK or picture.is_empty():
				printerr("PNG无法解码：", relative)
				quit(1)
				return
			png_count += 1
		elif relative.ends_with(".ogg"):
			var music: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_file(path)
			if music == null or music.get_length() <= 0:
				printerr("OGG无法解码：", relative)
				quit(1)
				return
			ogg_count += 1
			if relative.begins_with("sfx/"):
				sfx_count += 1
	Diagnostics.clear()
	var text: TextService = TextService.load_from(directory.path_join("text"))
	var load_errors: Array[Dictionary] = []
	for diagnostic: Dictionary in Diagnostics.history():
		if diagnostic["code"] != &"text.control_needs_research":
			load_errors.append(diagnostic)
	Diagnostics.clear()
	if text.available_locales().size() != 2 or not load_errors.is_empty():
		printerr("语言包加载失败：", load_errors)
		quit(1)
		return
	var text_count: int = 0
	for code: StringName in text.available_locales():
		text.set_locale(code)
		var package: Dictionary = JSON.parse_string(
			PackFiles.read_text(directory.path_join("text/" + String(code).to_lower() + ".json"))
		)
		for identifier: String in package["entries"]:
			var entry: Dictionary = package["entries"][identifier]
			var parameters: Array = []
			for binding: Dictionary in entry["bindings"]:
				var spec: String = binding["format"]
				parameters.append("合成参数" if spec.to_lower().ends_with("s") else 1)
			var ref: TextRef = TextRef.new()
			ref.id = StringName(identifier)
			ref.args = parameters
			var result: FormattedText = text.format(ref)
			for control: TextControl in result.controls:
				if control.at < 0 or control.at > result.text.length():
					printerr("格式化后控制位置越界：", identifier)
					quit(1)
					return
			text_count += 1
	if PackFiles.exists(directory.path_join("sfx/index.json")) and sfx_count != 8:
		printerr("原版音效OGG数量错误：", sfx_count)
		quit(1)
	else:
		print("完整包验收：PNG=", png_count, "，OGG=", ogg_count, "，格式化文案=", text_count)
		print("DEC-SFX全部解码：", sfx_count)
		print("data_version=", data.data_version())
		quit(0)
