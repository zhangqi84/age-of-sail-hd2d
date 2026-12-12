# 验收：无（A3 ⑥ 王宫：王-08／王-10 证书卡、王-11 申请国籍后果卡、王-12／王-13 援助结果卡；只加展示，规则不变）
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func _pairs(card: InfoCardSpec) -> Array:
	for section: Dictionary in card.sections:
		if section["kind"] == InfoCardSpec.PAIRS:
			return section["rows"]
	return []


func _cell(rows: Array, row: int, column: int) -> Variant:
	var cells: Array = rows[row]
	return cells[column]


func test_certificate_card_shape() -> void:
	var ctx: FlowContext = context()
	var item: int = ctx.data.id_of(&"original:item:35")
	if item < 0:
		item = 0
	var card: InfoCardSpec = PermitCertificate.spec(ctx, item, 0)
	assert_eq(card.placement, InfoCardSpec.PLACE_CENTER, "证书卡居中")
	assert_eq(card.backdrop, FortuneCard.BACKDROP, "卷轴底")
	assert_eq(card.crest, PermitCertificate.CREST, "王室火漆")
	assert_eq(card.title.id, TaskUi.item(ctx, item).id, "证书名是物品名")
	assert_eq(card.sections.size(), 2, "居中正文＋落款")
	var body_kind: StringName = card.sections[0]["kind"]
	assert_eq(body_kind, InfoCardSpec.CENTERED, "正文居中")
	var lines: Array = card.sections[0]["rows"]
	assert_eq(lines.size(), 1, "私掠许可证正文只有持有人（不加规则说明）")
	var holder: TextRef = lines[0]
	assert_eq(holder.id, TextRef.ui("palace.certificate.holder").id, "持有人")
	var sign_kind: StringName = card.sections[1]["kind"]
	assert_eq(sign_kind, InfoCardSpec.SIGN, "落款段")
	var signs: Array = card.sections[1]["rows"]
	var signer: TextRef = signs[0]
	assert_eq(signer.id, TextRef.ui("palace.certificate.signer").id, "落款")


func test_gold_aid_shows_card_then_463() -> void:
	var ctx: FlowContext = context()
	var nation: NationState = ctx.state.nations[0]
	nation.capital_port_id = 0
	nation.gold_aid_thousands = 5
	ctx.state.player.money = 1000
	ui.choices = [Choice.answer(0)]
	await PalaceGoldFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 6000, "照旧付款")
	assert_eq(ui.menus.size(), 1)
	var card: InfoCardSpec = ui.menus[0] as InfoCardSpec
	assert_not_null(card, "领到后出资金援助卡")
	var rows: Array = _pairs(card)
	var amount: TextRef = _cell(rows, 0, 1)
	assert_eq(amount.args, [5000], "援助金额")
	assert_eq(ui.texts[-1].id, FacilityText.message(463).id, "卡后照旧说 463")


func test_ship_aid_card_values() -> void:
	var ctx: FlowContext = context()
	var definition: ShipTypeDef = ctx.data.ship_type(1)
	var rows: Array = _pairs(PalaceAidCard.ship(definition))
	assert_eq(rows.size(), 4, "船型、耐久、载货、炮门")
	var durability: String = _cell(rows, 1, 1)
	var capacity: String = _cell(rows, 2, 1)
	var cannons: String = _cell(rows, 3, 1)
	assert_eq(durability, str(definition.base_durability))
	assert_eq(capacity, str(definition.capacity))
	assert_eq(cannons, str(definition.cannon_slots))


func test_defect_card_is_plain_question_default_no() -> void:
	var ctx: FlowContext = context()
	var card: ConfirmCardSpec = PalaceDefectFlow.card(ctx)
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION, "纯问句，不写后果（用户 11-12）")
	assert_true(card.checks.is_empty())
	assert_true(card.default_no, "不可逆，焦点默认否")
	assert_eq(card.ask.id, FacilityText.message(458).id)


func test_tax_certificate_adds_two_told_lines() -> void:
	var ctx: FlowContext = context()
	var lines: Array = PermitCertificate.spec(ctx, 0, 0, true).sections[0]["rows"]
	assert_eq(lines.size(), 3, "免税两行＋持有人（落款另段）")
	var rule: TextRef = lines[0]
	assert_eq(rule.id, TextRef.ui("palace.certificate.tax_rule").id)
	var plain: Array = PermitCertificate.spec(ctx, 0, 0).sections[0]["rows"]
	assert_eq(plain.size(), 1, "私掠许可证正文只有持有人")


## 主导 11-16 王-10：证书卡标题与获得短讯的道具名都不带国别标记；短讯一行、深墨，位置同其他短讯（左下）。
func test_granted_slip_is_one_line_without_nation_marker() -> void:
	assert_eq(ItemSlipPainter.plain_name("免税证(P)"), "免税证")
	assert_eq(ItemSlipPainter.plain_name("私掠许可书（E）"), "私掠许可书")
	assert_eq(ItemSlipPainter.plain_name("航海日志"), "航海日志", "不带标记的名字不动")
	var ctx: FlowContext = context()
	var event: GameEvent = GameEvent.new()
	event.type = &"economy.item_granted"
	event.data = {"item_id": 0, "slot": 0}
	var label: Callable = func(ref: TextRef) -> String: return String(ref.id)
	var card: Dictionary = NoticeFeed.new().content(ctx, label, event)
	var painter: Variant = card.get("painter")
	assert_true(painter is ItemSlipPainter, "单行道具短讯")
	assert_false(card.has("corner"), "用户 11-16：短讯统一左下，不另设停靠角")
	var line: String = card.get("title", "")
	assert_true(line.begins_with("ui:notice.item_granted "), "“获得”后接道具名，同一行")
	var icons: Array = card.get("icons", [])
	assert_eq(icons.size(), 2, "先专属图后共用图")


func test_certificate_title_drops_nation_marker() -> void:
	var ctx: FlowContext = context()
	var card: InfoCardSpec = PermitCertificate.spec(ctx, 0, 0, true)
	assert_true(card.plain_title, "证书卡标题去国别标记")
	assert_false(InfoCardSpec.new().plain_title, "其他信息卡不动")
