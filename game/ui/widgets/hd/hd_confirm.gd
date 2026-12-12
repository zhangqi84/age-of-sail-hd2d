# A0 确认框（用户 2026-11-10 选 A）：
#   card   羊皮纸确认卡：红蜡封、问句（按词折行）、可列出受影响的条目，金色“是”、木色“否”同大
#          （样板：战利品清单问句卡、购买确认卡）。游戏内的问句用这款。
#   system 系统确认框：深底金线（按键设置页“恢复默认”等）；GameUi（HdConfirmLayout）与 QuitPrompt 另行自建。
#          钮按焦点着色：焦点在哪颗哪颗金底（UiSkinHd.style_choices_by_focus，用户 11-19 定）。
# 只负责搭出画面和两颗钮，回答由调用方接 yes / no 的 pressed，默认焦点由调用方给。
class_name HdConfirm
extends RefCounted

const CARD_WIDTH: float = 720.0
const BUTTON: Vector2 = Vector2(170, 62)


## 返回 [面板, “是”钮, “否”钮]。items 为卡片里要列出的条目（可空）。
static func card(
	art: ArtResolver,
	question: String,
	items: PackedStringArray,
	yes: String,
	no: String,
	k: float,
	width: float = CARD_WIDTH
) -> Array:
	var box: PanelContainer = HdWidgets.panel(art, &"m", k, true)
	box.name = "HdConfirmCard"
	box.custom_minimum_size.x = width * k
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", roundi(16 * k))
	box.add_child(body)
	var seal: CenterContainer = CenterContainer.new()
	body.add_child(seal)
	var wax: TextureRect = TextureRect.new()
	wax.texture = UiSkinHd.texture(art, "notice.seal.loot")
	wax.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wax.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wax.custom_minimum_size = Vector2(72, 72) * k
	seal.add_child(wax)
	var ask: Label = HdWidgets.line(body, question, 30, ParchmentSkin.INK, k, true)
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	TextFit.apply(ask, TextFit.Mode.WRAP)
	if not items.is_empty():
		var listed: VBoxContainer = VBoxContainer.new()
		listed.name = "HdConfirmItems"
		body.add_child(listed)
		for item: String in items:
			var row: Label = HdWidgets.line(listed, item, 26, ParchmentSkin.MUTED, k)
			TextFit.apply(row, TextFit.Mode.ELLIPSIS)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", roundi(28 * k))
	body.add_child(buttons)
	var yes_button: Button = HdWidgets.button(buttons, art, yes, &"primary", k, BUTTON)
	var no_button: Button = HdWidgets.button(buttons, art, no, &"secondary", k, BUTTON)
	return [box, yes_button, no_button]


## 系统确认框（深底金线），返回 [面板, “是”钮, “否”钮]。钮按焦点着色（用户 11-19 定）。
static func system(
	art: ArtResolver, question: String, yes: String, no: String, k: float, width: float = CARD_WIDTH
) -> Array:
	var box: PanelContainer = PanelContainer.new()
	box.name = "HdConfirmSystem"
	box.add_theme_stylebox_override(&"panel", UiSkinHd.panel(art))
	box.custom_minimum_size.x = width * k
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", roundi(20 * k))
	box.add_child(body)
	var ask: Label = HdWidgets.line(body, question, 28, UiSkinHd.SECONDARY, k)
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	TextFit.apply(ask, TextFit.Mode.WRAP)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", roundi(28 * k))
	body.add_child(buttons)
	var pair: Array[Button] = []
	for caption: String in [yes, no]:
		var choice: Button = Button.new()
		choice.text = caption
		choice.focus_mode = Control.FOCUS_ALL
		choice.custom_minimum_size = BUTTON * k
		# 系统框的“是／否”与羊皮纸卡同一字号下限。
		choice.add_theme_font_size_override(&"font_size", TextFit.font_size(28, k))
		buttons.add_child(choice)
		pair.append(choice)
	UiSkinHd.style_choices_by_focus(pair, k * 1.5)
	return [box, pair[0], pair[1]]
