# 现代显示偏好独立于原版五项设置；不经规则交互、不产生随机。
# 系统设置（图 14）：纸面四个分页签，底边提示随设备切换。
# 每行“名称　◁ 值 ▷”或进度条、说明栏、底部“恢复默认”“返回”，屏幕底部按键提示条。
class_name PreferencesPanel
extends PanelContainer
signal changed(values: Dictionary)
signal closed
signal fullscreen_requested
signal help_requested
## 主导 10-27：游戏中齿轮菜单的“返回标题画面”“退出游戏”（各自弹居中是/否确认，由宿主处理）。
signal return_title_requested
signal quit_requested
signal ui_sound(kind: StringName)
const SystemPage = preload("res://game/ui/system_page.gd")
const QUALITY_LABELS: Array[String] = [
	"preferences.quality.low", "preferences.quality.medium", "preferences.quality.high"
]
## RC-260：存档设置三行的说明键与刻度条两端的字（左、右）。
const SAVE_NOTES: Dictionary = {
	"enabled_option_2": "music_switch", "scroll_range": "sea_follow", "sea_delay": "sea_speed"
}
const SCALE_ENDS: Dictionary = {
	"scroll_range": ["preferences.scale.tight", "preferences.scale.loose"],
	"sea_delay": ["preferences.scale.fast", "preferences.scale.slow"],
}
## 分页顺序固定：游戏、声音、画面、操作。
const PAGES: Array[String] = ["game", "sound", "screen", "controls"]
## 恢复默认时每页恢复哪些键（window、volume 为嵌套键，操作页恢复按键设置）。
const PAGE_KEYS: Array[Array] = [
	["locale", "text_speed", "anim_speed"],
	["volume", "original_sfx"],
	["window", "ui_scale_percent", "quality_tier", "storm_shake"],
	["city_default_run", "sea_steering", "keymaps"],
]
## 四页同一高度，翻页时不跳动。
const PANEL_SIZE: Vector2 = Vector2(1320, 810)
const NOTE_HEIGHT: float = 78.0
## 说明栏与上面选项区之间的留白（1920 像素）。
const NOTE_GAP: float = 12.0
## 背后画面：取屏幕的低一级 mipmap（相当于降采样）再九点平均，压暗到四成多（定稿：背景模糊压暗）。
## 只在开着设置时画一层全屏，代价是一次屏幕拷贝。
const BLUR_SHADER: String = """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float lod = 3.0;
uniform float dim = 0.45;
void fragment() {
	vec2 step = SCREEN_PIXEL_SIZE * exp2(lod) * 1.5;
	vec3 sum = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			sum += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * step, lod).rgb;
		}
	}
	COLOR = vec4(sum / 9.0 * dim, 1.0);
}
"""
## 宿主在打开前设定：show 为真时底部按钮行加“返回标题画面”“退出游戏”；allowed 为假时两项灰掉，
## 悬停或聚焦时在按钮行上方写 reason（甲规则：海战、单挑、剧情演出、结局中不能中途离开）。
var leave: Dictionary = {}
## RC-260：存档里的原版设置（背景音乐、镜头跟船、自动航行快慢）。save_source 返回当前局的设置，
## 没有进行中的局时返回 null，这三行不列；改动交给 save_apply(字段, 新值)，由规则层守卫与生效。
var save_source: Callable
var save_apply: Callable
var save_settings: SessionSettings
var platform: PlatformServices
var text_service: TextService
var values: Dictionary
var page: int = 0
var _area: Rect2
## 从帮助页回来时宿主重新 open：回到原来那一页、焦点回到“现代帮助”。
var _resume: String = ""
var _resume_page: int = 0
var _art: ArtResolver
var _built_scale: float = 0.0
var _shade: ColorRect
var _hints: HdKeyHints
var _body: VBoxContainer
var _tabs: Array[Button] = []
var _scroll_panel: PanelContainer
var _scroll: ScrollContainer
var _column: VBoxContainer
var _note: Label
var _back: Button
var _restore: Button
var _restore_prompt: QuitPrompt
## 按键设置页（A4 键-1 A）：整屏羊皮纸面板，盖在本面板之上；本面板只留背后的模糊压暗。
var _hd_bindings: HdBindingPage
var _bindings_button: Button
var _frame_scroll: FrameScrollController
var _first: Button


func open(document: Dictionary, text: TextService) -> void:
	values = document.duplicate(true)
	text_service = text
	save_settings = null
	var current: Variant = save_source.call() if save_source.is_valid() else null
	if current is SessionSettings:
		save_settings = current
	var resume: String = _resume
	_resume = ""
	page = _resume_page if not resume.is_empty() else 0
	if is_instance_valid(_hd_bindings):
		_hd_bindings.hide()
		_show_frame(true)
	_build()
	show()
	var again: Button = find_child(resume, true, false) as Button if not resume.is_empty() else null
	(again if again != null else _first).grab_focus()


func _label(key: String, args: Array = []) -> String:
	return text_service.plain(TextRef.ui(key, args))


func back_button() -> Button:
	return _back


func _build() -> void:
	for old: Node in [_frame_scroll, _body, _hints]:
		if is_instance_valid(old):
			if old.get_parent() != null:
				old.get_parent().remove_child(old)
			old.queue_free()
	if _art == null:
		_art = HdMenuLayout.art if HdMenuLayout.art != null else ArtResolver.new()
	_built_scale = UiScale.factor
	var k: float = UiScale.factor / 1.5
	var paper: StyleBoxTexture = HdWidgets.panel_style(_art, &"l", k)
	paper.content_margin_left = 78 * k
	paper.content_margin_right = 78 * k
	paper.content_margin_top = 0.0
	paper.content_margin_bottom = 46 * k
	add_theme_stylebox_override(&"panel", paper)
	if not is_instance_valid(_shade):
		# 让背景先于纸面渲染，跟随设置页显隐和释放。隔一层 Node2D 避免参与面板的容器排版。
		var background: Node2D = Node2D.new()
		background.show_behind_parent = true
		add_child(background)
		_shade = ColorRect.new()
		_shade.name = "Shade"
		_shade.color = Color(0, 0, 0, 0.55)
		var shader: Shader = Shader.new()
		shader.code = BLUR_SHADER
		var blur: ShaderMaterial = ShaderMaterial.new()
		blur.shader = shader
		_shade.material = blur
		_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		background.add_child(_shade)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override(&"separation", roundi(16 * k))
	add_child(_body)
	_body.minimum_size_changed.connect(_refit, CONNECT_DEFERRED)
	var title: Label = Label.new()
	title.name = "Title"
	title.text = _label("preferences.title")
	SystemPage.title(title, _art, k)
	_body.add_child(title)
	_body.add_child(_tab_row())
	_scroll_panel = PanelContainer.new()
	_scroll_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var surround: StyleBoxEmpty = StyleBoxEmpty.new()
	surround.content_margin_top = 28 * k
	surround.content_margin_bottom = 28 * k
	_scroll_panel.add_theme_stylebox_override(&"panel", surround)
	_body.add_child(_scroll_panel)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# G7：键盘/手柄移动焦点时自动滚动到可见区域。
	_scroll.follow_focus = true
	_scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_scroll_panel.add_child(_scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override(&"separation", roundi(8 * k))
	_scroll.add_child(_column)
	_rows()
	# RC-260：说明和上面的选项区之间留一段空白。
	var gap: Control = Control.new()
	gap.name = "NoteGap"
	gap.custom_minimum_size.y = SettingsRows.px(NOTE_GAP)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(gap)
	_body.add_child(_note_bar())
	_body.add_child(_button_row())
	_scroll.resized.connect(_fit_rows)
	_hints = SystemPage.hints(self, _art, text_service, _label("preferences.hint.adjust"), true)
	if not is_instance_valid(_restore_prompt):
		_restore_prompt = QuitPrompt.new()
		_restore_prompt.name = "RestorePrompt"
		_restore_prompt.top_level = true
		add_child(_restore_prompt)
		_restore_prompt.ui_sound.connect(func(kind: StringName) -> void: ui_sound.emit(kind))
		_restore_prompt.answered.connect(_restore_answered)
	_frame_scroll = FrameScrollController.new()
	add_child(_frame_scroll)
	_frame_scroll.bind(_scroll, _column, _scroll_panel, _art, _frame_scroll_live)
	_frame_scroll.layout(UiScale.factor, 0)
	_show_page(page, false)
	_place_overlays()


## 整列滚动只在本页可操作时接鼠标；按键页、恢复默认问句（RC-299）在场时让给它们。
func _frame_scroll_live() -> bool:
	if not visible or _bindings_open():
		return false
	return not (is_instance_valid(_restore_prompt) and _restore_prompt.visible)


func _tab_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Tabs"
	row.custom_minimum_size.y = SettingsRows.px(SettingsRows.TAB_HEIGHT)
	row.add_theme_constant_override(&"separation", roundi(SettingsRows.px(8)))
	_tabs.clear()
	for index: int in PAGES.size():
		var tab: Button = Button.new()
		tab.name = "Tab_" + PAGES[index]
		tab.text = _label("preferences.tab." + PAGES[index])
		tab.pressed.connect(_turn_to.bind(index))
		row.add_child(tab)
		_tabs.append(tab)
	return row


func _rows() -> void:
	# CONTENT-3：语言列表取已加载的语言包，新增语言包不改代码。
	var locales: Array = []
	for code: StringName in text_service.available_locales():
		locales.append(String(code).to_lower())
	_first = _cycle("locale", locales, 0)
	_first.name = "Locale"
	_cycle("text_speed", [0, 1, 2, 4], 0).name = "TextSpeed"
	_cycle("anim_speed", [0, 1, 2, 4], 0).name = "AnimSpeed"
	# 海上表现镜头已改为持续居中跟随旗舰（DEC-MODERNIZE），隐藏旧“镜头跟船”行；scroll_range 字段仍保留兼容存档。
	_save_row("sea_delay", "SeaSpeed", 0)
	_save_row("enabled_option_2", "MusicSwitch", 1)
	_nested_cycle(
		"volume", "music", "MusicVolume", "preferences.music_volume", range(0, 101, 10), 1
	)
	_nested_cycle("volume", "sfx", "SfxVolume", "preferences.sfx_volume", range(0, 101, 10), 1)
	_cycle("original_sfx", [true, false], 1).name = "OriginalSfx"
	if platform != null and platform.supports_window_settings():
		_nested_cycle(
			"window", "mode", "WindowMode", "preferences.window_mode", ["windowed", "fullscreen"], 2
		)
		var sizes: Array = [null]
		for preset: Vector2i in platform.window_presets():
			sizes.append([preset.x, preset.y])
		# 全屏时窗口尺寸灰显、不隐藏，免得行位跳动。
		var size_row: Button = _nested_cycle(
			"window", "size", "WindowSize", "preferences.window_size", sizes, 2
		)
		size_row.disabled = values["window"]["mode"] != "windowed"
		SettingsRows.update_disabled(size_row)
	_cycle("ui_scale_percent", [80, 90, 100, 125, 150], 2).name = "UiScalePercent"
	# M7-25 / hd2d.md §7：画质档位，未设置（自动）时用平台 device_tier()。
	_cycle("quality_tier", [null, "low", "medium", "high"], 2).name = "QualityTier"
	# DEC-HD2D-DETAILS 第 5 条：暴风镜头摇晃默认关，只影响 HD-2D 海上视图。
	_cycle("storm_shake", [false, true], 2).name = "StormShake"
	# 用户 2026-11-24：城市里方向键、十字键默认走还是默认跑（按住 app_run／RT 反过来）。
	_cycle("city_default_run", [false, true], 3).name = "CityDefaultRun"
	_cycle("sea_steering", [false, true], 3).name = "SeaSteering"
	_bindings_button = _entry("InputBindings", "bindings.title", "bindings", _open_bindings)
	_entry("Help", "preferences.help", "help", _ask_help.bind("Help"))


## 打开帮助；from 记下从哪个钮进的，回来时焦点落回去。
func _ask_help(from: String) -> void:
	ui_sound.emit(&"confirm")
	_resume = from
	_resume_page = page
	help_requested.emit()


func _note_bar() -> PanelContainer:
	var bar: PanelContainer = PanelContainer.new()
	bar.name = "Note"
	bar.custom_minimum_size.y = SettingsRows.px(NOTE_HEIGHT)
	var shade: StyleBoxFlat = StyleBoxFlat.new()
	shade.bg_color = Color.TRANSPARENT
	shade.border_color = Color(ParchmentSkin.LINE, 0.65)
	shade.border_width_top = maxi(1, roundi(SettingsRows.px(2)))
	# 框内上下留白，文字不贴边；分隔线之上的空白由 _build 另加。
	shade.content_margin_left = SettingsRows.px(24)
	shade.content_margin_right = SettingsRows.px(24)
	shade.content_margin_top = SettingsRows.px(14)
	shade.content_margin_bottom = SettingsRows.px(14)
	bar.add_theme_stylebox_override(&"panel", shade)
	_note = Label.new()
	_note.name = "NoteText"
	# 一行放不下时截成省略号，不折行（文案长度由 test_rc260_settings_rows 把关）。
	_note.autowrap_mode = TextServer.AUTOWRAP_OFF
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ParchmentSkin.text(_note, ParchmentSkin.MUTED, TextFit.font_size(28, UiScale.factor / 1.5))
	bar.add_child(_note)
	return bar


## 底部按钮行：“恢复默认”“返回”，游戏中再加“返回标题画面”“退出游戏”（#681，同一行）。
func _button_row() -> VBoxContainer:
	var holder: VBoxContainer = VBoxContainer.new()
	holder.name = "Footer"
	var reason: Label = Label.new()
	reason.name = "LeaveReason"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reason.text = leave.get("reason", "")
	ParchmentSkin.text(reason, ParchmentSkin.MUTED, TextFit.font_size(24, UiScale.factor / 1.5))
	reason.hide()
	holder.add_child(reason)
	var line: HBoxContainer = HBoxContainer.new()
	line.name = "LeaveRow"
	line.add_theme_constant_override(&"separation", roundi(SettingsRows.px(12)))
	holder.add_child(line)
	_restore = _footer_button(line, "Restore", "preferences.restore", _ask_restore)
	# A4 帮-4 B：底部按钮行加“帮助”，任何一页都点得到（“操作”页里的那一行照留）。
	_footer_button(line, "HelpFooter", "preferences.help", _ask_help.bind("HelpFooter"))
	if not leave.get("show", false):
		line.add_spacer(false)
		_back = _footer_button(line, "Done", "common.back", _close)
		return holder
	# RC-261：两项分开放行。“返回标题”照 10-27 规则，场面结束才放行；“退出游戏”随时可用。
	var rows: Array[Array] = [
		[
			"ReturnTitle",
			"preferences.return_title",
			return_title_requested,
			leave.get("title_allowed", true)
		],
		["QuitGame", "preferences.quit_game", quit_requested, leave.get("quit_allowed", true)],
	]
	for row: Array in rows:
		var request: Signal = row[2]
		var node: String = row[0]
		var key: String = row[1]
		var allowed: bool = row[3] == true
		var button: Button = _footer_button(
			line,
			node,
			key,
			func() -> void:
				ui_sound.emit(&"confirm")
				request.emit()
		)
		button.disabled = not allowed
		if not allowed:
			# 灰项仍可悬停、聚焦，好让鼠标、键盘、手柄都能看到原因。
			button.focus_mode = Control.FOCUS_ALL
			for shown: Signal in [button.mouse_entered, button.focus_entered]:
				shown.connect(reason.show)
			for gone: Signal in [button.mouse_exited, button.focus_exited]:
				gone.connect(reason.hide)
	line.add_spacer(false)
	_back = _footer_button(line, "Done", "common.back", _close)
	return holder


func _footer_button(line: HBoxContainer, node: String, key: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node
	button.text = _label(key)
	MenuFocus.follow_pointer(button, _frame_scroll_live)
	button.pressed.connect(action)
	_watch_cursor(button)
	line.add_child(button)
	var k: float = UiScale.factor / 1.5
	HdWidgets.style_button(button, _art, &"secondary", k)
	var width: float = 226 if node in ["Restore", "ReturnTitle"] else 190
	button.custom_minimum_size = Vector2(width * k, UiScale.target(64.0 / 1.5))
	return button


func _close() -> void:
	ui_sound.emit(&"cancel")
	hide()
	closed.emit()


## 一行设置：按下进下一档，左右键或 ◁ ▷ 前后调。
func _cycle(key: String, choices: Array, on_page: int) -> Button:
	var button: Button = _row(key, on_page, &"cycle")
	var refresh: Callable = func() -> void:
		var shown: String = _display_value(key, values[key])
		button.text = _label("preferences." + key, [shown])
		SettingsRows.show_value(button, _value_text(key, shown))
	var adjust: Callable = func(delta: int, _wrap: bool) -> void:
		ui_sound.emit(&"confirm")
		values[key] = choices[posmod(choices.find(values[key]) + delta, choices.size())]
		changed.emit(values.duplicate(true))
		if key == "locale":
			# RC-047：宿主收到 changed 后已切换语言；整页按新语言重建，其余选项和说明不等关掉重开才换。
			_build()
			(_column.get_node(^"Locale") as Button).grab_focus()
		else:
			refresh.call()
	_bind(button, adjust)
	refresh.call()
	return button


func _nested_cycle(
	group: String, key: String, node_name: String, label_key: String, choices: Array, on_page: int
) -> Button:
	var volume: bool = group == "volume"
	var note: String = key + "_volume" if volume else group + "_" + key
	var button: Button = _row(note, on_page, &"volume" if volume else &"cycle")
	button.name = node_name
	var refresh: Callable = func() -> void:
		var shown: String = _nested_display(key, values[group][key])
		button.text = _label(label_key, [shown])
		var fraction: float = -1.0
		if volume:
			var percent: int = values[group][key]
			fraction = percent / 100.0
		SettingsRows.show_value(button, shown, fraction)
	var adjust: Callable = func(delta: int, wrap: bool) -> void:
		ui_sound.emit(&"confirm")
		var index: int = choices.find(values[group][key]) + delta
		# 音量用左右键、◁ ▷ 调到两端停住；按下整行（回车、点击）仍循环，只用键盘也能调到每一档。
		var wrapped: int = (
			clampi(index, 0, choices.size() - 1)
			if volume and not wrap
			else posmod(index, choices.size())
		)
		values[group][key] = choices[wrapped]
		changed.emit(values.duplicate(true))
		if key == "mode":
			_build()
			(_column.get_node(^"WindowMode") as Button).grab_focus()
		else:
			refresh.call()
	button.set_meta(&"refresh", refresh)
	_bind(button, adjust)
	var track: Control = button.get_node_or_null(^"SettingsRow/Value/Hit") as Control
	if track != null:
		track.gui_input.connect(
			func(event: InputEvent) -> void:
				var click: InputEventMouseButton = event as InputEventMouseButton
				if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
					return
				var fraction: float = clampf(click.position.x / maxf(track.size.x, 1.0), 0.0, 1.0)
				values[group][key] = roundi(fraction * 10.0) * 10
				ui_sound.emit(&"confirm")
				changed.emit(values.duplicate(true))
				refresh.call()
				button.grab_focus()
				track.accept_event()
		)
	refresh.call()
	return button


## RC-260：存档设置一行。背景音乐是开关（◁ 开/关 ▷）；两项数值是两端写字的刻度条（左右键、点条调），
## 不显示内部数值。镜头跟船：左“紧”右“松”，越往右 scroll_range 越大；自动航行快慢：左“快”右“慢”，
## 越往右 sea_delay 越大（原版值越大每步等得越久）。两行都是左边更紧、更快（用户 11-09 定）。数值含义与存档字段不变。
func _save_row(field: String, node: String, on_page: int) -> void:
	if save_settings == null:
		return
	var note: String = SAVE_NOTES[field]
	var music: bool = field == "enabled_option_2"
	var button: Button = _row(note, on_page, &"cycle" if music else &"scale")
	button.name = node
	if not music:
		var ends: Array = SCALE_ENDS[field]
		var low: String = ends[0]
		var high: String = ends[1]
		SettingsRows.set_ends(button, _label(low), _label(high))
	var refresh: Callable = func() -> void:
		var position: int = _scale_position(field)
		var shown: String = (
			_label("preferences.on" if save_settings.enabled_option_2 else "preferences.off")
			if music
			else _label("preferences.name." + note)
		)
		button.text = shown
		SettingsRows.show_value(button, shown, -1.0 if music else position / 10.0)
	var adjust: Callable = func(delta: int, wrap: bool) -> void:
		ui_sound.emit(&"confirm")
		if music:
			_apply_save(field, not save_settings.enabled_option_2)
		else:
			var raw: int = _scale_position(field) + delta
			_set_scale(field, posmod(raw, 11) if wrap else clampi(raw, 0, 10))
		refresh.call()
	_bind(button, adjust)
	var track: Control = button.get_node_or_null(^"SettingsRow/Value/Hit") as Control
	if track != null:
		track.gui_input.connect(
			func(event: InputEvent) -> void:
				var click: InputEventMouseButton = event as InputEventMouseButton
				if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
					return
				ui_sound.emit(&"confirm")
				_set_scale(
					field, roundi(clampf(click.position.x / maxf(track.size.x, 1.0), 0, 1) * 10)
				)
				refresh.call()
				button.grab_focus()
				track.accept_event()
		)
	refresh.call()


## 刻度条位置 0–10（左到右）就是存档值。
func _scale_position(field: String) -> int:
	var raw: Variant = save_settings.get(field)
	var value: int = 0
	if raw is int:
		value = raw
	return value


func _set_scale(field: String, position: int) -> void:
	_apply_save(field, position)


func _apply_save(field: String, value: Variant) -> void:
	if save_apply.is_valid():
		save_apply.call(field, value)


## 入口型行（按键设置、现代帮助）：右端写“›”。
func _entry(node: String, key: String, note: String, action: Callable) -> Button:
	var button: Button = _row(note, 3, &"entry", _label(key))
	button.name = node
	button.text = _label(key)
	button.pressed.connect(action)
	return button


func _row(note: String, on_page: int, kind: StringName, title: String = "") -> Button:
	var button: Button = Button.new()
	button.set_meta(&"page", on_page)
	button.set_meta(&"note", "preferences.desc." + note)
	SettingsRows.dress(
		button, title if not title.is_empty() else _label("preferences.name." + note), kind, _art
	)
	button.focus_entered.connect(func() -> void: _note.text = _label(str(button.get_meta(&"note"))))
	# 整行悬停由 FrameScrollController 统一处理，恢复默认等弹窗在场时不接管。
	_watch_cursor(button)
	_column.add_child(button)
	return button


func _bind(button: Button, adjust: Callable) -> void:
	button.set_meta(&"adjust", adjust)
	button.pressed.connect(adjust.bind(1, true))
	for side: int in 2:
		var step: Button = button.get_node_or_null(
			NodePath("SettingsRow/Value/" + ("Previous" if side == 0 else "Next"))
		)
		if step != null:
			step.pressed.connect(
				func() -> void:
					if not button.disabled:
						adjust.call(-1 if side == 0 else 1, false)
						# 切语言、窗口模式会整页重建，这一行已离树，焦点由重建处给。
						if button.is_inside_tree():
							button.grab_focus()
			)


func _value_text(key: String, shown: String) -> String:
	if key == "anim_speed":
		return _label("preferences.value.times", [shown])
	if key == "ui_scale_percent":
		return _label("preferences.value.percent", [shown])
	return shown


func _display_value(key: String, value: Variant) -> String:
	if key == "sea_steering":
		return _label(
			"preferences.steering.gradual" if value == true else "preferences.steering.classic"
		)
	if key in ["original_sfx", "storm_shake", "city_default_run"]:
		return _label("preferences.on" if value == true else "preferences.off")
	if key == "locale":
		return text_service.self_name(text_service.package_for(str(value)))
	if key == "quality_tier":
		if value == null:
			var tier: int = platform.device_tier() if platform != null else Hd2dStage.TIER_HIGH
			return _label("preferences.quality.auto", [_label(QUALITY_LABELS[tier])])
		return _label(QUALITY_LABELS[Hd2dStage.TIER_NAMES[value]])
	return str(value)


## 切到第 index 页：页签换样子，只显示这一页的行；focus 为真时焦点落到本页第一行。
func _show_page(index: int, focus: bool = true) -> void:
	page = posmod(index, PAGES.size())
	for tab_index: int in _tabs.size():
		SettingsRows.dress_tab(_tabs[tab_index], tab_index == page, _art)
	var first: Button = null
	for child: Node in _column.get_children():
		var row: Button = child as Button
		if row == null:
			continue
		row.visible = row.get_meta(&"page", 0) == page
		if row.visible and first == null and not row.disabled:
			first = row
	_fit_rows()
	_scroll.scroll_vertical = 0
	if is_instance_valid(_frame_scroll):
		_frame_scroll.refresh.call_deferred()
	if first != null:
		_note.text = _label(str(first.get_meta(&"note")))
		if focus:
			first.grab_focus()


func _turn_to(index: int) -> void:
	if index == page:
		return
	ui_sound.emit(&"cursor")
	_show_page(index)


func _ask_restore() -> void:
	ui_sound.emit(&"confirm")
	_restore_prompt.open(text_service, TextRef.ui("preferences.restore_confirm"))
	_place_overlays()


## 恢复默认只恢复当前页。
func _restore_answered(yes: bool) -> void:
	if not yes:
		_restore.grab_focus()
		return
	var defaults: Dictionary = AppSettings.defaults()
	for key: String in PAGE_KEYS[page]:
		var fresh: Variant = defaults.get(key)
		if fresh is Dictionary:
			var table: Dictionary = fresh
			fresh = table.duplicate(true)
		values[key] = fresh
	changed.emit(values.duplicate(true))
	_build()
	_restore.grab_focus()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _bindings_open():
		return
	if _restore_prompt.visible:
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_unhandled_input(event)
		if (
			GameInputActions.matches(event, &"ui_accept")
			or GameInputActions.matches(event, &"ui_up")
			or GameInputActions.matches(event, &"ui_down")
			or GameInputActions.matches(event, &"ui_left")
			or GameInputActions.matches(event, &"ui_right")
		):
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _bindings_open():
		return
	if _restore_prompt.visible:
		return
	var typed: InputEventKey = event as InputEventKey
	var key: Key = typed.keycode if typed != null else KEY_NONE
	var fresh: bool = typed != null and typed.pressed and not typed.echo
	if GameInputActions.pressed(event, &"app_cancel"):
		_close()
	elif (
		(fresh and key in [KEY_Q, KEY_E])
		or (
			GameInputActions.pressed(event, &"app_page_up")
			or GameInputActions.pressed(event, &"app_page_down")
		)
	):
		var back: bool = key == KEY_Q or GameInputActions.pressed(event, &"app_page_up")
		ui_sound.emit(&"cursor")
		_show_page(page + (-1 if back else 1))
	elif fresh and key == KEY_R:
		_ask_restore()
	elif not event is InputEventMouse and GameInputActions.pressed(event, &"app_confirm"):
		# GameInputActions的手柄A不属于引擎ui_accept；只补未消费的手柄事件。
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is Button and is_ancestor_of(focus) and not (focus as Button).disabled:
			(focus as Button).pressed.emit()
	elif (
		GameInputActions.pressed(event, &"app_left", true)
		or GameInputActions.pressed(event, &"app_right", true)
	):
		var focus: Control = get_viewport().gui_get_focus_owner()
		var left: bool = GameInputActions.pressed(event, &"app_left", true)
		if focus is Button and _column.is_ancestor_of(focus) and focus.has_meta(&"adjust"):
			if not (focus as Button).disabled:
				var adjust: Callable = focus.get_meta(&"adjust")
				adjust.call(-1 if left else 1, false)
		elif focus is Button and focus.get_parent() is HBoxContainer:
			_step_footer(focus as Button, -1 if left else 1)
		else:
			return
	elif (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
	):
		_step_rows(-1 if GameInputActions.pressed(event, &"app_up", true) else 1)
	else:
		return
	get_viewport().set_input_as_handled()


## 上下移焦点：本页各行之后接底部按钮行，首尾相接。
func _step_rows(delta: int) -> void:
	var available: Array[Button] = []
	for child: Node in _column.get_children():
		if child is Button and (child as Button).visible and not (child as Button).disabled:
			available.append(child as Button)
	available.append(_restore)
	var index: int = available.find(get_viewport().gui_get_focus_owner())
	if index < 0 and get_viewport().gui_get_focus_owner() is Button:
		index = available.size() - 1
	available[posmod(index + delta, available.size())].grab_focus()


func _step_footer(from: Button, delta: int) -> void:
	var line: Node = from.get_parent()
	var buttons: Array[Button] = []
	for child: Node in line.get_children():
		if child is Button and (child as Button).focus_mode != Control.FOCUS_NONE:
			buttons.append(child as Button)
	buttons[posmod(buttons.find(from) + delta, buttons.size())].grab_focus()


## G9：平台回退窗口设置后同步面板值与尺寸按钮文字；不重建、不移动焦点。
func sync_window(window: Dictionary) -> void:
	if not values.has("window"):
		return
	values["window"] = window.duplicate(true)
	if not is_instance_valid(_column):
		return
	var button: Button = _column.get_node_or_null("WindowSize") as Button
	if button != null and button.has_meta(&"refresh"):
		var refresh: Callable = button.get_meta(&"refresh")
		refresh.call()


func _nested_display(key: String, value: Variant) -> String:
	if key == "mode":
		return _label("preferences." + str(value))
	if value == null:
		# 未指定尺寸时写当前实际分辨率（全屏时为屏幕分辨率），不写“工程默认”。
		var window: Dictionary = values.get("window", {})
		var current: Vector2i = (
			DisplayServer.screen_get_size()
			if window.get("mode", "windowed") != "windowed"
			else (get_window().size if is_inside_tree() else Vector2i.ZERO)
		)
		if current != Vector2i.ZERO:
			return "%d × %d" % [current.x, current.y]
		return _label("preferences.window_default")
	if value is Array:
		var dimensions: Array = value
		return "%s × %s" % [dimensions[0], dimensions[1]]
	return str(value)


## 让同页选项尽量整行露出。大倍率时先压缩行距与留白，仍放不下再滚动。
func _fit_rows() -> void:
	var visible_rows: Array[Button] = []
	for child: Node in _column.get_children():
		if child is Button and (child as Button).visible:
			visible_rows.append(child as Button)
	if visible_rows.is_empty():
		return
	var k: float = UiScale.factor / 1.5
	var count: int = visible_rows.size()
	var gap: int = roundi((16 if count <= 3 else 5) * k)
	_column.add_theme_constant_override(&"separation", gap)
	# 小屏操作页增加海上操控后，优先让出上下留白，保留触控行高与完整帮助行。
	# 用外框高度计算，避免随滚动区缩放反复改变边距。确需滚动时仍给翻页按钮留位。
	var spare: float = _scroll_panel.size.y - count * UiScale.target(38) - gap * (count - 1)
	var margin: float = 28 * k
	if PAGES[page] == "controls" and spare >= 0:
		margin = minf(margin, floorf(spare * 0.5))
	var surround: StyleBox = _scroll_panel.get_theme_stylebox(&"panel")
	if not is_equal_approx(surround.content_margin_top, margin):
		surround.content_margin_top = margin
		surround.content_margin_bottom = margin
	var space: float = (_scroll.size.y - gap * (count - 1)) / count
	var height: float = clampf(floorf(space), UiScale.target(38), 88 * k)
	for row: Button in visible_rows:
		row.custom_minimum_size.y = height


## 安全区去掉顶栏与底条，优先让选项区滚动，页签、说明与操作留在屏内。
func fit_area(area: Rect2) -> void:
	_area = area
	if (
		visible
		and is_instance_valid(_body)
		and not is_equal_approx(_built_scale, UiScale.factor)
		and _frame_scroll_live()
	):
		var focus: Control = get_viewport().gui_get_focus_owner()
		var previous: String = str(focus.name) if focus != null and is_ancestor_of(focus) else ""
		_build()
		var again: Button = (
			find_child(previous, true, false) as Button if not previous.is_empty() else null
		)
		if again != null:
			again.grab_focus()
	var wanted: Vector2 = Vector2(SettingsRows.px(PANEL_SIZE.x), SettingsRows.px(PANEL_SIZE.y))
	# 在提示条以上居中，避免高倍率小窗下底部按钮被盖住（RC-050）。
	var room: Vector2 = area.size - Vector2(0, SettingsRows.px(86))
	if is_instance_valid(_body):
		var tight: bool = room.y < SettingsRows.px(700)
		var paper: StyleBox = get_theme_stylebox(&"panel")
		paper.content_margin_bottom = SettingsRows.px(26 if tight else 46)
		paper.content_margin_left = SettingsRows.px(42 if tight else 78)
		paper.content_margin_right = paper.content_margin_left
		var gap: int = roundi(SettingsRows.px(4 if tight else 12))
		if _body.get_theme_constant(&"separation") != gap:
			_body.add_theme_constant_override(&"separation", gap)
		(_body.get_node(^"NoteGap") as Control).visible = not tight
		(_body.get_node(^"Title") as Label).custom_minimum_size.y = SettingsRows.px(
			62 if tight else 80
		)
		(_body.get_node(^"Tabs") as Control).custom_minimum_size.y = SettingsRows.px(
			58 if tight else 76
		)
		for tab: Button in _tabs:
			tab.custom_minimum_size.y = UiScale.target((58 if tight else 76) / 1.5)
	size = wanted.min(room)
	position = area.position + ((room - size) * 0.5).max(Vector2.ZERO)
	if is_instance_valid(_frame_scroll):
		_frame_scroll.refresh.call_deferred()
	_place_overlays()


## 建行时最小高度一度很大，控件被撑高后不会自己缩回；页签收起其余行后要再摆一次（RC-050）。
func _refit() -> void:
	if _area.has_area():
		fit_area(_area)


func _place_overlays() -> void:
	if not is_inside_tree():
		return
	var screen: Rect2 = get_viewport().get_visible_rect()
	if is_instance_valid(_shade):
		_shade.global_position = screen.position
		_shade.size = screen.size
	if is_instance_valid(_hints):
		_hints.fit(DisplayLayout.safe_rect(screen.size), UiScale.factor / 1.5)
	if is_instance_valid(_restore_prompt) and _restore_prompt.visible:
		_restore_prompt.fit_area(screen)
	if is_instance_valid(_hd_bindings) and _hd_bindings.visible:
		_hd_bindings.fit_area(screen)


func _watch_cursor(button: Button) -> void:
	button.focus_entered.connect(func() -> void: ui_sound.emit(&"cursor"))


func _bindings_open() -> bool:
	return is_instance_valid(_hd_bindings) and _hd_bindings.visible


## 按键设置页开着时本面板收起（保持 visible，背后的模糊压暗层照留）。
func _show_frame(on: bool) -> void:
	self_modulate.a = 1.0 if on else 0.0


func _open_bindings() -> void:
	ui_sound.emit(&"confirm")
	_body.hide()
	_hints.hide()
	_show_frame(false)
	if not is_instance_valid(_hd_bindings):
		_hd_bindings = HdBindingPage.new()
		_hd_bindings.name = "HdBindingPage"
		add_child(_hd_bindings)
		_hd_bindings.changed.connect(_keymaps_changed)
		_hd_bindings.ui_sound.connect(func(kind: StringName) -> void: ui_sound.emit(kind))
		_hd_bindings.closed.connect(
			func() -> void:
				_show_frame(true)
				_body.show()
				SystemPage.update_hints(
					_hints, text_service, _label("preferences.hint.adjust"), true
				)
				_hints.show()
				_bindings_button.grab_focus()
				_refit()
		)
	_hd_bindings.open(values.get("keymaps"), text_service, get_viewport().get_visible_rect())


func _keymaps_changed(keymaps: Dictionary) -> void:
	values["keymaps"] = keymaps.duplicate(true)
	changed.emit(values.duplicate(true))
