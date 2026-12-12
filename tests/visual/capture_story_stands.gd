# 验收：无（用户 12-09 剧情立绘“像站在对话框上”改前改后实拍，不由 GUT 自动执行；带窗口运行）
# 发布配置（art_release 特性、HD 皮肤）下，酒馆背景上开剧情层与剧情框，逐个说话人单人位截整屏：
# --before 1 时关掉按人物摆（StoryStandFit.enabled），即改前的按方框摆。
# 用法：godot --path <repo> --resolution 1920x1080 -s res://tests/visual/capture_story_stands.gd -- \
#   --data <内容目录> --outpath <目录> --size 1920x1080 --members 36,1,89 [--before 1] \
#   [--backdrop facility:pub_0_day] [--say 36=马修·路易|船长，是这啊，是这！]
extends SceneTree

var _out: String = ""


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func() -> void: ToolQuit.quit(self, 3))
	var release: Callable = _release_feature
	ArtResolver.feature_probe = release
	ViewSet.feature_probe = release
	UiSkin.feature_probe = release
	_run.call_deferred()


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


func _arg(key: String, fallback: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find(key)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else fallback


func _run() -> void:
	var parts: PackedStringArray = _arg("--size", "1920x1080").split("x")
	var size: Vector2i = Vector2i(parts[0].to_int(), parts[1].to_int())
	root.size = size
	DisplayServer.window_set_size(size)
	_out = _arg("--outpath", OS.get_user_data_dir().path_join("story-stands"))
	DirAccess.make_dir_recursive_absolute(_out)
	StoryStandFit.enabled = _arg("--before", "0") != "1"
	# 与游戏组合根同样按窗口定界面倍率：剧情框是底部通栏（倍率 1.0 时只有设计宽度的 2/3）。
	UiScale.configure(1.0, 100, Vector2(size))
	var art: ArtResolver = ArtResolver.new(_arg("--data", "res://data"), "res://content/art")
	HdMenuLayout.art = art
	var stage: Control = Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(stage)
	var back: TextureRect = TextureRect.new()
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.texture = (
		art.resolve(StringName(_arg("--backdrop", "facility:pub_0_day")), &"shared") as Texture2D
	)
	stage.add_child(back)
	var box: GameTextBox = GameTextBox.new()
	root.add_child(box)
	box.portrait.resolver = art
	# 与游戏组合根（GameUiCoordinator）同样给文字框套 HD 主题：剧情框只在 HD 面板样式上转成不透明底板。
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_hans")
	theme.default_font_size = UiScale.font_size(24)
	UiSkinHd.set_locale(&"zh_hans")
	UiSkin.apply(theme, art)
	box._panel.theme = theme
	UiSkin.prepare_root(box._panel)
	box.normal_ink = FacilityChrome.dialogue_ink(false)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	root.add_child(overlay)
	overlay.configure(art, box)
	# --say 号=名牌|台词：指定某张立绘的名牌与台词（马修·路易是 36 号，SNR3 酒馆这句前 cc 36）。
	var said: Dictionary = {}
	var spec: String = _arg("--say", "")
	if not spec.is_empty():
		said[spec.get_slice("=", 0).to_int()] = spec.get_slice("=", 1).split("|")
	overlay.cue_label = func(cue: StageCue) -> String:
		var pair: PackedStringArray = said.get(cue.face, PackedStringArray())
		return pair[0] if pair.size() > 1 else "立绘 %d" % cue.face
	overlay.begin_event("capture:story-stands", StoryPresenterBase.TIER_B, false)
	for raw: String in _arg("--members", "36,1,89").split(","):
		var member: int = raw.to_int()
		overlay.select_window(1, [1] as Array[int])
		overlay.show_portrait(1, member)
		var cue: StageCue = StageCue.new()
		cue.face = member
		cue.window = 1
		overlay.apply_cue(cue)
		var line: FormattedText = FormattedText.new()
		var pair: PackedStringArray = said.get(member, PackedStringArray())
		line.text = pair[1] if pair.size() > 1 else "今晚的酒我请了，船长。（立绘 %d）" % member
		box.present(line)
		box.tick(60.0)
		for frame: int in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		var path: String = _out.path_join("stand_%d.png" % member)
		image.save_png(path)
		print("NK2_STAND member=%d path=%s" % [member, path])
	ToolQuit.quit(self, 0)
