# 系统页面（回想、存读档、设置）的纸面行与操作提示。输入、应答仍由各页面负责。
extends RefCounted


static func row(button: Button, art: ArtResolver, k: float, lead: float = 0.0) -> void:
	var clear: StyleBoxEmpty = StyleBoxEmpty.new()
	clear.content_margin_left = lead * k
	var hover: StyleBoxTexture = HdPaper.row(art, "list.row.hover", k, lead)
	var focus: StyleBoxTexture = HdPaper.row(art, "list.row.selected", k, lead)
	button.add_theme_stylebox_override(&"normal", clear)
	button.add_theme_stylebox_override(&"disabled", clear)
	button.add_theme_stylebox_override(&"hover", hover)
	for state: StringName in [&"focus", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, focus)
	for color: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_hover_pressed_color",
		&"font_focus_color"
	]:
		button.add_theme_color_override(color, ParchmentSkin.INK)
	button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.MUTED)


static func title(label: Label, art: ArtResolver, k: float) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.custom_minimum_size = Vector2(440, 80) * k
	label.add_theme_stylebox_override(&"normal", HdPaper.scroll(art, k, 68))
	ParchmentSkin.text(label, ParchmentSkin.INK, TextFit.font_size(38, k), true)


## 操作条独立于面板的缩放、滚动与容器排版，随页面一同隐藏或释放。
static func hints(
	parent: Control, art: ArtResolver, text: TextService, action: String, settings: bool = false
) -> HdKeyHints:
	var bar: HdKeyHints = HdKeyHints.new()
	bar.name = "HintBar"
	bar.top_level = true
	bar.follows_input = true
	bar.steady = true
	bar.drawn_caps = true
	bar.min_width = 0.0
	bar.set_art(art)
	parent.add_child(bar)
	update_hints(bar, text, action, settings)
	return bar


## 重新绑定按键后立即刷新。无可选项的列表只提示返回。
static func update_hints(
	bar: HdKeyHints, text: TextService, action: String, settings: bool = false
) -> void:
	var label: Callable = func(key: String) -> String:
		return text.plain(TextRef.ui(key)) if text != null else key
	var back: String = label.call("common.back")
	var select: String = label.call("hud.hint.select")
	var mouse: Array = [["mouse_right", "", back]]
	if not action.is_empty():
		mouse.push_front(["mouse_left", "", action])
	var sets: Dictionary = {&"mouse": mouse}
	for kind: String in ["keyboard", "gamepad"]:
		var items: Array = []
		if settings:
			var turn: String = label.call("preferences.hint.page")
			items.append(
				(
					["", "Q / E", turn]
					if kind == "keyboard"
					else _pair(&"app_page_up", &"app_page_down", kind, text, turn)
				)
			)
		if not action.is_empty():
			items.append(_pair(&"app_up", &"app_down", kind, text, select))
		if settings:
			items.append(_pair(&"app_left", &"app_right", kind, text, action))
		elif not action.is_empty():
			items.append(_cap(&"app_confirm", kind, text, action))
		items.append(_cap(&"app_cancel", kind, text, back))
		sets[&"keyboard" if kind == "keyboard" else &"controller"] = items
	bar.show_hints(sets)


static func _pair(
	first: StringName, second: StringName, kind: String, text: TextService, words: String
) -> Array:
	var left: Array = _cap(first, kind, text, "")
	var right: Array = _cap(second, kind, text, words)
	right.append_array([left[0], left[1]])
	return right


static func _cap(action: StringName, kind: String, text: TextService, words: String) -> Array:
	var caps: Array[PackedStringArray] = []
	if InputMap.has_action(action):
		caps = GameInputBindings.binding_caps(action, kind, text)
	if caps.is_empty():
		return ["", text.plain(TextRef.ui("modern.unassigned")) if text != null else "–", words]
	return [caps[0][0], caps[0][1], words]
