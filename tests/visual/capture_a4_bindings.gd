# 验收：无（A4 按键设置页实拍，供“定稿帧｜实机”对照；定稿帧 键-02、03、04、06、08、08b）
# 发布配置（art_release 特性）加 HD 皮肤，在一块海色底上开设置面板再进按键设置页，逐帧停住截图。
# 不装配整局游戏：背后的场景只是模糊压暗的衬底，核对的是面板本身。只截图，不写偏好。
# 用法（要窗口，不能无头）：
#   godot --path <repo> --resolution 1920x1080 -s res://tests/visual/capture_a4_bindings.gd -- \
#     --data <内容目录> --outpath <目录> --size 1920x1080
extends SceneTree

var _out: String = ""
var _size: Vector2i = Vector2i(1920, 1080)
var _page: HdBindingPage


func _initialize() -> void:
	var release: Callable = _release_feature
	ArtResolver.feature_probe = release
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
	_size = Vector2i(int(parts[0]), int(parts[1]))
	DisplayServer.window_set_size(_size)
	root.size = _size
	_out = _arg("--outpath", "user://a4cap")
	DirAccess.make_dir_recursive_absolute(_out)
	UiScale.configure(1.0, 100, Vector2(_size))
	GameInputActions.register()
	GameInputBindings.reset()
	var sea: ColorRect = ColorRect.new()
	sea.color = Color8(38, 74, 112)
	sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(sea)
	var text: TextService = TextService.load_from("res://content/text")
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(theme, ArtResolver.new())
	var preferences: PreferencesPanel = PreferencesPanel.new()
	preferences.theme = theme
	preferences.platform = DesktopPlatformServices.new()
	root.add_child(preferences)
	preferences.open(AppSettings.defaults(), text)
	preferences.fit_area(Rect2(Vector2.ZERO, Vector2(_size)))
	await _wait(10)
	preferences._open_bindings()
	_page = preferences._hd_bindings
	await _wait(10)
	_key(KEY_UP)
	_key(KEY_DOWN)
	await _shot("key02_normal")
	_page._focus_cell(_page._order.find(&"app_sidebar_2"), 0)
	await _shot("key08b_longest_cell")
	_page._focus_cell(_page._order.find(&"app_stop"), 0)
	_page.cell(&"app_stop", "keyboard").pressed.emit()
	await _shot("key03_waiting")
	_key(KEY_TAB)
	await _shot("key04_conflict")
	_key(KEY_ESCAPE)
	_page._pager.go(0)
	_page._reset.grab_focus()
	_page._reset.pressed.emit()
	await _shot("key06_reset_confirm")
	quit(0)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _wait(frames: int) -> void:
	for index: int in frames:
		await process_frame


func _shot(name: String) -> void:
	await _wait(12)
	var path: String = _out.path_join("%s_%dx%d.png" % [name, _size.x, _size.y])
	root.get_texture().get_image().save_png(path)
	print("NK2_A4_SHOT %s" % path)
