# A3 ⑤ 银行常驻账本卡（定稿帧 08 银-01／银-03，用户选 B）：命令列右侧一张羊皮纸卡，写现金、存款或欠款
# （欠款用警示红）、可再贷与两种月息。根菜单、金额输入、成交对白期间一直在；数字随成交当帧刷新，
# 变了闪一下金边。数据只读 EconomyService.bank_ledger()（#1277），不改规则。
# 挂接：FacilityView.set_place → attach，_fit_hd → fit，close_facility → hide_in；数量卡经 below 摆在卡下。
class_name BankLedger
extends PanelContainer

const NAME: String = "BankLedger"
## 定稿帧 08 的位置与大小（1920 设计单位，相对设施设计区左上）。
const RECT: Rect2 = Rect2(410, 132, 636, 292)
## 账本卡与下方金额输入卡的间距（定稿帧 424→454）。
const GAP: float = 24.0
const TITLE_SIZE: int = 34
const ROW_SIZE: int = 28
## 行名字号与信息卡两栏行一致（InfoCardView：标签 26 淡墨、数值 28 粗体）。
const NAME_SIZE: int = 26
const RATE_SIZE: int = 24
const ROW_GAP: int = 8
## 卡内边距（比通用羊皮纸卡 48×36 窄，账本卡与金额卡叠起来不压对白框的名牌）。
const PAD: Vector2 = Vector2(40, 24)
## 行名一栏宽（定稿帧放得下四个字：“可再贷”之类），数字靠右占余下宽度。
const NAME_WIDTH: float = 150.0
const FLASH_SECONDS: float = 0.6
const FLASH_GOLD: Color = Color("d8a640")
const ROWS: Array[StringName] = [&"cash", &"balance", &"credit"]

## () -> Dictionary：EconomyService.bank_ledger。
var source: Callable = Callable()
var _k: float = -1.0
var _names: Dictionary[StringName, Label] = {}
var _values: Dictionary[StringName, Label] = {}
var _title: Label
var _rates: Label
var _flash: Panel
var _shown: Array[String] = []


static func find(view: FacilityView) -> BankLedger:
	return view.get_node_or_null(NAME) as BankLedger


## 设施宿主每次进设施时调用：有经济服务就挂上数据源（不是银行时 fit 会收起）。
static func attach(view: FacilityView, ctx: FlowContext) -> void:
	var ledger: BankLedger = find(view)
	var economy: EconomyService = null
	if ctx.services != null:
		economy = ctx.services.economy as EconomyService
	if economy == null:
		if ledger != null:
			ledger.source = Callable()
		return
	if ledger == null:
		ledger = BankLedger.new()
		ledger.name = NAME
		ledger.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ledger.hide()
		view.add_child(ledger)
	ledger.source = economy.bank_ledger


## 设施版式重排时调用：银行显示并刷新，其他设施、剧情接管时收起。
static func fit(view: FacilityView) -> void:
	var ledger: BankLedger = find(view)
	if ledger == null:
		return
	var shown: bool = (
		view.facility == &"bank"
		and ledger.source.is_valid()
		and view.covers.is_empty()
		and view._art != null
	)
	ledger.visible = shown
	if not shown:
		ledger._shown.clear()
		return
	var k: float = view.layout_scale() / 1.5
	ledger._build(view._art, k)
	ledger.refresh(view.heading_formatter)
	ledger.position = view.design_area().position + RECT.position * k
	ledger.size = Vector2(
		RECT.size.x * k, maxf(RECT.size.y * k, ledger.get_combined_minimum_size().y)
	)


static func hide_in(view: FacilityView) -> void:
	var ledger: BankLedger = find(view)
	if ledger != null:
		ledger.hide()
		ledger._shown.clear()


## 数量卡摆位：银行账本卡在场时，返回卡下方的位置与宽度（高为 0）；不在场返回空矩形。
static func below(view: FacilityView) -> Rect2:
	if view == null or not view.visible:
		return Rect2()
	var ledger: BankLedger = find(view)
	if ledger == null or not ledger.visible:
		return Rect2()
	var k: float = view.layout_scale() / 1.5
	return Rect2(
		ledger.global_position + Vector2(0, ledger.size.y + GAP * k), Vector2(ledger.size.x, 0)
	)


## 读一次账本并写进卡里；与上次显示不同时闪金边。label 把 TextRef 变成当前语言的字。
func refresh(label: Callable) -> void:
	if not source.is_valid() or _values.is_empty():
		return
	var ledger: Dictionary = source.call()
	var cash: int = ledger["cash"]
	var balance: int = ledger["balance"]
	var limits: Dictionary = ledger["limits"]
	var credit: int = limits.get(BankRules.BORROW, -1)
	var deposit_rate: int = ledger["deposit_rate"]
	var loan_rate: int = ledger["loan_rate"]
	var debt: bool = balance < 0
	var texts: Array[String] = [
		_text(label, TextRef.ui("facility.bank.cash")),
		_text(label, DisplayFormat.purse(cash)),
		_text(label, TextRef.ui("facility.bank.debt" if debt else "facility.bank.savings")),
		_text(label, TextRef.ui("money.coins", [absi(balance)])),
		_text(label, TextRef.ui("facility.bank.credit")),
		_text(label, TextRef.ui("money.coins", [maxi(credit, 0)])),
	]
	for index: int in ROWS.size():
		var key: StringName = ROWS[index]
		_names[key].text = texts[index * 2]
		_values[key].text = texts[index * 2 + 1]
	_values[&"balance"].add_theme_color_override(
		&"font_color", ConfirmCardView.SHORT_INK if debt else ParchmentSkin.INK
	)
	_title.text = _text(label, TextRef.ui("facility.bank.ledger"))
	_rates.text = _text(label, TextRef.ui("facility.bank.rates", [deposit_rate, loan_rate]))
	if not _shown.is_empty() and _shown != texts:
		_blink()
	_shown = texts


func value_text(key: StringName) -> String:
	return _values[key].text if _values.has(key) else ""


func name_text(key: StringName) -> String:
	return _names[key].text if _names.has(key) else ""


func value_color(key: StringName) -> Color:
	return _values[key].get_theme_color(&"font_color") if _values.has(key) else Color.WHITE


func _build(art: ArtResolver, k: float) -> void:
	if is_equal_approx(_k, k) and not _values.is_empty():
		return
	_k = k
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_names.clear()
	_values.clear()
	var style: StyleBoxTexture = ParchmentSkin.panel(art, k)
	style.content_margin_left = PAD.x * k
	style.content_margin_right = PAD.x * k
	style.content_margin_top = PAD.y * k
	style.content_margin_bottom = PAD.y * k
	add_theme_stylebox_override(&"panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", roundi(ROW_GAP * k))
	column.set_meta(&"ui_logical_separation", roundi(ROW_GAP * k) / (k * 1.5))
	add_child(column)
	_title = Label.new()
	_title.name = "Title"
	ParchmentSkin.text(_title, ParchmentSkin.INK, _font(TITLE_SIZE, k), true)
	_logical(_title)
	TextFit.apply(_title, TextFit.Mode.ELLIPSIS)
	column.add_child(_title)
	var rule: Control = HdWidgets.rule(column, art, k)
	rule.set_meta(&"ui_logical_minimum", rule.custom_minimum_size / (k * 1.5))
	for key: StringName in ROWS:
		var row: HBoxContainer = HBoxContainer.new()
		row.name = String(key).capitalize()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		var caption: Label = Label.new()
		caption.name = "Name"
		caption.custom_minimum_size.x = NAME_WIDTH * k
		caption.set_meta(&"ui_logical_minimum", caption.custom_minimum_size / (k * 1.5))
		ParchmentSkin.text(caption, ParchmentSkin.MUTED, _font(NAME_SIZE, k))
		_logical(caption)
		TextFit.apply(caption, TextFit.Mode.ELLIPSIS)
		row.add_child(caption)
		var value: Label = Label.new()
		value.name = "Value"
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ParchmentSkin.text(value, ParchmentSkin.INK, _font(ROW_SIZE, k), true)
		_logical(value)
		TextFit.apply(value, TextFit.Mode.SHRINK)
		row.add_child(value)
		_names[key] = caption
		_values[key] = value
	_rates = Label.new()
	_rates.name = "Rates"
	ParchmentSkin.text(_rates, ParchmentSkin.MUTED, _font(RATE_SIZE, k))
	_logical(_rates)
	TextFit.apply(_rates, TextFit.Mode.SHRINK)
	column.add_child(_rates)
	_flash = Panel.new()
	_flash.name = "Flash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge: StyleBoxFlat = StyleBoxFlat.new()
	edge.draw_center = false
	edge.border_color = FLASH_GOLD
	edge.set_border_width_all(maxi(2, roundi(4 * k)))
	edge.set_corner_radius_all(roundi(8 * k))
	_flash.add_theme_stylebox_override(&"panel", edge)
	_flash.modulate.a = 0.0
	add_child(_flash)
	_shown.clear()


## 成交后数字变了：金边亮起再淡出（PanelContainer 会把 Flash 铺满整张卡）。
func _blink() -> void:
	if not is_instance_valid(_flash):
		return
	_flash.modulate.a = 1.0
	if not is_inside_tree():
		return
	var tween: Tween = create_tween()
	tween.tween_property(_flash, ^"modulate:a", 0.0, FLASH_SECONDS)


func flashing() -> bool:
	return is_instance_valid(_flash) and _flash.modulate.a > 0.0


static func _font(design: int, k: float) -> int:
	return TextFit.font_size(design, k)


## 登记逻辑字号，免得宿主换倍率时被 UiScale.rescale_controls 再放大一次（同 CrewAssignView）。
## 按设施版式倍率（k×1.5，1280 设计单位）折算，不读 UiScale.factor：换窗口时本卡可能先于宿主刷新倍率重建。
func _logical(label: Label) -> void:
	label.set_meta(&"ui_logical_font", label.get_theme_font_size(&"font_size") / (_k * 1.5))


static func _text(label: Callable, ref: TextRef) -> String:
	if label.is_valid():
		var shown: String = label.call(ref)
		return shown
	return String(ref.id)
