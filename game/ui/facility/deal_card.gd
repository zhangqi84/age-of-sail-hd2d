# A3 船-05 议价卡（定稿帧 23，用户 11-21 批）：子面板区的金额卡，不挂火漆。上半船图与船型、“新造　交期 N 天”，
# 细线下三行：要价（大字）、现有、付后；底部三钮：金“成交”（YES）、木“还价”（NO）、文字钮“算了”（取消）。
# 作答语义同原版：答“是”成交，答“否”进入议价；“算了”是现代新增的退出（直接退回，不说话、不付款）。
class_name DealCard
extends RefCounted

## 卡宽（1920 设计值，定稿帧 23）。
const WIDTH: float = 816.0
## 船图显示框。
const PICTURE: Vector2 = Vector2(180, 116)
const GAP: float = 16.0


static func build(view: ConfirmCardView, k: float) -> void:
	var spec: ConfirmCardSpec = view._spec
	var host: GameUi = view.host
	var column: VBoxContainer = view._column
	column.add_theme_constant_override(&"separation", roundi(10 * k))
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "DealHead"
	head.add_theme_constant_override(&"separation", roundi(100 * k))
	# 定稿帧 23：左上一张小船图（墨线稿），船型名与小字在它右侧；不放大（船况卡那张大图另有规格）。
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.texture = ShipArt.picture(view._art, spec.deal_ship_type)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = PICTURE * k
	head.add_child(picture)
	var names: VBoxContainer = VBoxContainer.new()
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title: Label = Label.new()
	title.name = "DealTitle"
	title.text = view._name()
	ParchmentSkin.text(title, ParchmentSkin.INK, ceili(36 * k), true)
	names.add_child(title)
	if spec.deal_sub != null:
		var sub: Label = Label.new()
		sub.name = "DealSub"
		sub.text = host.label(spec.deal_sub)
		ParchmentSkin.text(sub, ParchmentSkin.MUTED, ceili(26 * k))
		names.add_child(sub)
	head.add_child(names)
	column.add_child(head)
	view._rule(k)
	var unit: String = host.label(TextRef.ui("confirm.unit"))
	var asking: String = "%s %s" % [DisplayFormat.money(spec.amount), unit]
	_row(column, host.label(spec.caption), asking, 40, ParchmentSkin.INK, k, "DealAsking")
	_row(
		column,
		host.label(TextRef.ui("shipyard.deal.cash")),
		host.label(DisplayFormat.purse(spec.money)),
		28,
		ParchmentSkin.INK,
		k,
		"DealCash"
	)
	var after_ink: Color = ConfirmCardView.SHORT_INK if spec.money_after < 0 else ParchmentSkin.INK
	_row(
		column,
		host.label(TextRef.ui("shipyard.deal.after")),
		host.label(DisplayFormat.purse(spec.money_after)),
		28,
		after_ink,
		k,
		"DealAfter"
	)
	_footer(view, k)


static func _row(
	column: VBoxContainer,
	caption: String,
	value: String,
	size: int,
	ink: Color,
	k: float,
	name: String
) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = name
	var left: Label = Label.new()
	left.text = caption
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ParchmentSkin.text(left, ParchmentSkin.MUTED, ceili(28 * k))
	row.add_child(left)
	var right: Label = Label.new()
	right.text = value
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ParchmentSkin.text(right, ink, ceili(size * k), size > 28)
	row.add_child(right)
	column.add_child(row)


## 三钮：金钮“成交”、木钮“还价”固定样式（不随焦点换金钮），“算了”是带下划线的文字钮。
static func _footer(view: ConfirmCardView, k: float) -> void:
	var spec: ConfirmCardSpec = view._spec
	var host: GameUi = view.host
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "DealButtons"
	row.add_theme_constant_override(&"separation", roundi(40 * k))
	view._yes = view._button(host.label(spec.accept), ConfirmCardSpec.YES)
	ParchmentSkin.button(view._yes, view._art, "primary", ceili(30 * k))
	view._yes.custom_minimum_size = Vector2(190, 52) * k
	row.add_child(view._yes)
	view._no = view._button(host.label(spec.haggle), ConfirmCardSpec.NO)
	ParchmentSkin.button(view._no, view._art, "step", ceili(30 * k))
	view._no.custom_minimum_size = Vector2(190, 52) * k
	row.add_child(view._no)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var dismiss: Button = Button.new()
	dismiss.name = "DealDismiss"
	dismiss.text = host.label(spec.dismiss)
	dismiss.flat = true
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		dismiss.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	dismiss.add_theme_font_override(&"font", UiSkinHd.font(false))
	dismiss.add_theme_font_size_override(&"font_size", ceili(30 * k))
	dismiss.add_theme_color_override(&"font_color", ParchmentSkin.MUTED)
	for state: StringName in [&"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		dismiss.add_theme_color_override(state, ConfirmCardView.AMOUNT_COLOR)
	dismiss.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dismiss.pressed.connect(func() -> void: host.submit(Choice.cancel()))
	dismiss.mouse_entered.connect(dismiss.grab_focus)
	dismiss.draw.connect(func() -> void: _underline(dismiss))
	row.add_child(dismiss)
	view._column.add_child(row)


static func _underline(button: Button) -> void:
	var font: Font = button.get_theme_font(&"font")
	var size: int = button.get_theme_font_size(&"font_size")
	var width: float = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var color: Color = button.get_theme_color(
		&"font_focus_color" if button.has_focus() else &"font_color"
	)
	var left: float = (button.size.x - width) * 0.5
	var base: float = (button.size.y + font.get_height(size)) * 0.5 - font.get_descent(size) + 3.0
	button.draw_line(
		Vector2(left, base), Vector2(left + width, base), color, maxf(1.0, size / 14.0)
	)


## 子面板区：贴在命令列快照右侧、顶边对齐（同数量卡落点规则 B）；没有快照时居中。
static func place(view: ConfirmCardView, safe: Rect2, k: float) -> void:
	HdNumberGhost.restore_root(view.host)
	var panel: PanelContainer = view._panel
	panel.size = Vector2(minf(WIDTH * k, safe.size.x), 0)
	var size: Vector2 = panel.size.max(panel.get_combined_minimum_size())
	var at: Vector2 = safe.get_center() - size * 0.5
	var facility: FacilityView = view.host.facility_view
	var ghost: Control = (
		facility.get_node_or_null(HdNumberGhost.NAME) as Control
		if is_instance_valid(facility)
		else null
	)
	if ghost != null:
		at = Vector2(ghost.position.x + ghost.size.x + UiScale.px(GAP), ghost.position.y)
	at.x = minf(at.x, safe.end.x - size.x)
	panel.position = Vector2(at.x, minf(at.y, safe.end.y - size.y))
