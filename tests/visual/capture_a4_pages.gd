# 验收：无（A4 按键设置页、帮助页实拍，供“定稿帧｜实机”对照；定稿帧 键-02～08b、帮-02～07）
# 一个进程连续拍完全部帧与各档尺寸（主导 2026-11-18：不要每帧起新进程，窗口起在屏幕外、不抢焦点）。
# 画面渲染在离屏 SubViewport 里，尺寸与窗口大小无关，窗口可以很小。
# 发布配置（art_release 特性）加 HD 皮肤；背后只是一块海色衬底（模糊压暗后），核对的是面板本身。
# 用法（要窗口，不能无头）：
#   godot --path <repo> --position 6000,4000 --resolution 320x180 \
#     -s res://tests/visual/capture_a4_pages.gd -- \
#     --outpath <目录> [--sizes 1920x1080,1280x720] [--pages keys,help]
extends SceneTree

var _out: String = ""
var _canvas: SubViewport
var _size: Vector2i
var _text: TextService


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
	_out = _arg("--outpath", "user://a4cap")
	DirAccess.make_dir_recursive_absolute(_out)
	_text = TextService.load_from("res://content/text")
	var pages: PackedStringArray = _arg("--pages", "keys,help").split(",")
	for item: String in _arg("--sizes", "1920x1080,1280x720").split(","):
		var parts: PackedStringArray = item.split("x")
		_size = Vector2i(int(parts[0]), int(parts[1]))
		if "keys" in pages:
			await _stage()
			await _keys()
		if "help" in pages:
			await _stage()
			await _help()
	quit(0)


## 换一块干净的离屏画布（海色衬底）。
func _stage() -> void:
	if is_instance_valid(_canvas):
		_canvas.queue_free()
		await _wait(2)
	_canvas = SubViewport.new()
	_canvas.size = _size
	_canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_canvas.gui_embed_subwindows = true
	root.add_child(_canvas)
	UiScale.configure(1.0, 100, Vector2(_size))
	GameInputActions.register()
	GameInputBindings.reset()
	var sea: ColorRect = ColorRect.new()
	sea.color = Color8(38, 74, 112)
	sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.add_child(sea)


func _keys() -> void:
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(theme, ArtResolver.new())
	var preferences: PreferencesPanel = PreferencesPanel.new()
	preferences.theme = theme
	preferences.platform = DesktopPlatformServices.new()
	_canvas.add_child(preferences)
	preferences.open(AppSettings.defaults(), _text)
	preferences.fit_area(Rect2(Vector2.ZERO, Vector2(_size)))
	await _wait(10)
	preferences._open_bindings()
	var page: HdBindingPage = preferences._hd_bindings
	await _wait(10)
	_key(KEY_UP)
	_key(KEY_DOWN)
	await _shot("key02_normal")
	page._focus_cell(page._order.find(&"app_sidebar_2"), 0)
	await _shot("key08b_longest_cell")
	page._focus_cell(page._order.find(&"app_stop"), 0)
	page.cell(&"app_stop", "keyboard").pressed.emit()
	await _shot("key03_waiting")
	_key(KEY_TAB)
	await _shot("key04_conflict")
	_key(KEY_ESCAPE)
	page._pager.go(0)
	page._reset.grab_focus()
	page._reset.pressed.emit()
	await _shot("key06_reset_confirm")


func _help() -> void:
	var help: HdHelpPage = HdHelpPage.new()
	_canvas.add_child(help)
	help.open(_text, &"modern")
	await _shot("help02_controls_keyboard")
	help.set_device(&"controller")
	await _shot("help03_controls_gamepad")
	help.set_device(&"keyboard")
	help.turn_page(1)
	await _shot("help04_save")
	help.turn_page(3)
	await _shot("help05_credits")
	help.turn_page(1)
	await _wait(6)
	help._pager.go(60)
	await _shot("help06_licenses")


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		_canvas.push_input(event, true)


func _wait(frames: int) -> void:
	for index: int in frames:
		await process_frame


func _shot(name: String) -> void:
	await _wait(12)
	var path: String = _out.path_join("%s_%dx%d.png" % [name, _size.x, _size.y])
	_canvas.get_texture().get_image().save_png(path)
	print("NK2_A4_SHOT %s" % path)
