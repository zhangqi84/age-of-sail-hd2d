# 验收：无（A2 城市 12 定稿帧；用户 2026-11-11 批准还原计划）
# 港内配给面板（羊皮纸）的一行：行首图标（淡水、粮食）加深墨标签；预设档写“半量”“正常”，
# 用 stepper.preset 切图（当前值等于该档时用 selected 态）。只换外观，回答仍是 set 基数加目标值。
# 滑条保留（RC-276 要能直接拖到任意值；定稿帧未画滑条，此处以修复为准）。
class_name HdRationRow
extends RefCounted

## 1920 设计值：行首图标边长、预设档尺寸、预设档字号。
const ICON: float = 44.0
const PRESET: Vector2 = Vector2(96, 44)
## 加减钮边长（定稿帧深色方钮 number.minus / number.plus）。
const STEP: float = 44.0
const PRESET_SIZE: int = 24
## 主导 11-12“面板比原型大近一倍”：标签、数量字号与数量框照确认稿（框 96×44、字 24），滑条收短。
const LABEL_SIZE: int = 24
const FIELD: Vector2 = Vector2(96, 44)
const AMOUNT_SIZE: int = 24
const SLIDER: float = 120.0
const KNOB: float = 28.0
## 改动行金边：峰值保持、淡出的时长；亮金色（比纸面金线亮，1280×720 下也看得出）。
const FLASH_HOLD: float = 0.15
const FLASH_SECONDS: float = 0.45
const FLASH_GOLD: Color = Color("ffcf4a")
## 预设值 → 文案键；不在表里的值照数量写法写。
const NAMES: Dictionary[int, String] = {50: "rations.preset.half", 100: "rations.preset.normal"}
const STATES: Array = [
	[&"normal", "normal"],
	[&"hover", "hover"],
	[&"focus", "hover"],
	[&"pressed", "pressed"],
	[&"hover_pressed", "pressed"],
	[&"disabled", "normal"],
]


## 标签前加图标（淡水行 status.water、粮食行 status.food），标签改深墨。
static func caption(
	row: HBoxContainer, label: Label, field: Dictionary, art: ArtResolver, labeler: Callable
) -> void:
	var k: float = UiScale.factor / 1.5
	var water: bool = field.get("set", 0) == RationFlow.SET_WATER
	var picture: TextureRect = TextureRect.new()
	picture.name = "RowIcon"
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = UiSkinHd.icon_or_blank(art, "status.water" if water else "status.food")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2.ONE * ICON * k
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picture)
	# 确认稿写“淡水”（规则层行名是原版“水”；现有界面键 supply.water）。
	if water:
		label.text = str(labeler.call(TextRef.ui("supply.water")))
	ParchmentSkin.text(label, ParchmentSkin.INK, TextFit.font_size(LABEL_SIZE, k), true)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## 预设档按钮：“半量”“正常”，当前值正好是这一档时画成选中。
static func preset(
	row: HBoxContainer, art: ArtResolver, value: int, current: int, labeler: Callable, k: float
) -> Button:
	var button: Button = Button.new()
	var key: String = NAMES[value] if NAMES.has(value) else ""
	button.text = (str(labeler.call(TextRef.ui(key))) if not key.is_empty() else "%d%%" % value)
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = PRESET * k
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for pair: Array in STATES:
		var state: StringName = pair[0]
		var cut: String = "selected" if value == current and state == &"normal" else str(pair[1])
		var id: String = "stepper.preset." + cut
		if not HdWidgets.has_cut(art, id):
			continue
		var style: StyleBoxTexture = UiSkin.box(art, StringName("hd2d." + id))
		style.set_content_margin_all(0)
		button.add_theme_stylebox_override(state, style)
	for ink: StringName in HdSubPanel.INKS:
		button.add_theme_color_override(ink, ParchmentSkin.INK)
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(PRESET_SIZE, k))
	row.add_child(button)
	return button


## 加减钮换成定稿帧的深色方钮（number.minus / number.plus，切图里已画符号），不写字。
static func square_steps(stepper: HdStepper, art: ArtResolver, k: float) -> void:
	for pair: Array in [[stepper.minus, "minus"], [stepper.plus, "plus"]]:
		var button: Button = pair[0]
		var kind: String = pair[1]
		if not HdWidgets.has_cut(art, "number.%s.normal" % kind):
			continue
		button.text = ""
		button.custom_minimum_size = Vector2.ONE * STEP * k
		# 方钮不随行高拉长（拉长时切图会按平铺重复成两个符号）。
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var idle: StyleBoxTexture = UiSkin.box(art, StringName("hd2d.number.%s.normal" % kind))
		idle.set_content_margin_all(0)
		idle.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		idle.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		var down: StyleBox = idle
		if HdWidgets.has_cut(art, "number.%s.pressed" % kind):
			var pressed: StyleBoxTexture = UiSkin.box(
				art, StringName("hd2d.number.%s.pressed" % kind)
			)
			pressed.set_content_margin_all(0)
			pressed.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
			pressed.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
			down = pressed
		var off: StyleBoxTexture = idle.duplicate() as StyleBoxTexture
		off.modulate_color = Color(1, 1, 1, 0.45)
		for state: StringName in [&"normal", &"hover", &"focus"]:
			button.add_theme_stylebox_override(state, idle)
		for state: StringName in [&"pressed", &"hover_pressed"]:
			button.add_theme_stylebox_override(state, down)
		button.add_theme_stylebox_override(&"disabled", off)


## 数量框、字号、滑条按确认稿收小（纸面配给专用；数量框九宫按原图比例重取，见 HdPaper）。
static func compact(stepper: HdStepper, art: ArtResolver, k: float) -> void:
	var box: PanelContainer = stepper.find_child("HdStepperField", true, false) as PanelContainer
	if box != null:
		box.custom_minimum_size = FIELD * k
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if HdWidgets.has_cut(art, "parchment.field"):
			var style: StyleBoxTexture = HdPaper.nine(art, "parchment.field", HdPaper.PANEL, k)
			style.set_content_margin_all(0)
			box.add_theme_stylebox_override(&"panel", style)
	stepper._amount.add_theme_font_size_override(&"font_size", TextFit.font_size(AMOUNT_SIZE, k))
	stepper.slider.custom_minimum_size = Vector2(SLIDER, KNOB) * k
	stepper.slider.add_theme_icon_override(
		&"grabber", ParchmentSkin.icon(art, "slider.knob", KNOB * k)
	)
	stepper.slider.add_theme_icon_override(
		&"grabber_highlight", ParchmentSkin.icon(art, "slider.knob.hover", KNOB * k)
	)


## 面板底边说明“每日消耗按此比例”（淡墨小字，居中，排在各行之后）。
static func footer(column: VBoxContainer, labeler: Callable) -> void:
	var k: float = UiScale.factor / 1.5
	var line: Label = Label.new()
	line.name = "RationFooter"
	line.text = labeler.call(TextRef.ui("rations.footer"))
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ParchmentSkin.text(line, ParchmentSkin.MUTED, TextFit.font_size(20, k))
	column.add_child(line)
	# 列 ready 时各行还没加进来：等这一帧排完再挪到最后（确认稿说明在面板底边）。
	column.move_child.call_deferred(line, -1)


## A2 城市 12：改动的行闪一下金边（峰值保持 0.15 秒，共约 0.45 秒淡出）；画在行的绘制里，不占布局。
static func flash(row: Control, k: float) -> void:
	row.set_meta(&"flash", 1.0)
	row.draw.connect(
		func() -> void:
			var alpha: float = row.get_meta(&"flash", 0.0)
			if alpha <= 0.0:
				return
			# 上下画在行外沿；左右收进行内（面板滚动区按行宽裁剪，画在外面会被裁掉）。
			var pad: float = 4.0 * k
			var width: float = maxf(3.0, 4.0 * k)
			var edge: Rect2 = Rect2(
				Vector2(width * 0.5, -pad), Vector2(row.size.x - width, row.size.y + pad * 2.0)
			)
			var gold: Color = FLASH_GOLD
			gold.a = alpha
			row.draw_rect(edge, gold, false, width)
	)
	var fade: Tween = row.create_tween()
	fade.tween_interval(FLASH_HOLD)
	fade.tween_method(
		func(alpha: float) -> void:
			row.set_meta(&"flash", alpha)
			row.queue_redraw(),
		1.0,
		0.0,
		FLASH_SECONDS - FLASH_HOLD
	)
