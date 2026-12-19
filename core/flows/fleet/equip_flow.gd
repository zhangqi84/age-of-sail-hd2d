# DEC-CANNON-REPLACE-HINT（RC-228）：选数量和付款前写明现有炮、改装后的炮；换型写明原炮全部替换。
# 规则不变：同型累加，换型替换，旧炮不退钱。
class_name EquipFlow
extends RefCounted

## 装炮问门数：MESSAGE 271（0x2248），出处见 run 里的注释。
const ASK: StringName = &"dos-zh:MESSAGE.DAT:byte:00002248"


## K08提供本次已按地区/可用性计算的炮型单价；此层不猜价格或稀有炮抽取。
func run(
	ctx: FlowContext, fleet: FleetService, ship_uid: int, unit_prices: Dictionary[int, int]
) -> FlowResult:
	if ctx.services.economy == null:
		Diagnostics.warn(&"fleet.economy_unwired")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var ship: Ship = ctx.state.ship(ship_uid)
	var desc: FleetShip = fleet.descriptor(ship_uid)
	if ship == null or desc == null or desc.activity != 1:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var options: Array[MenuOption] = []
		var shown_prices: Dictionary[int, int] = {}
		# MOD07:C:DOS-EN:OVERLAY:equipment-type，七种炮是规则编码，不是可扩展实体ID。
		for stored_type: int in range(1, 8):
			if unit_prices.has(stored_type) and unit_prices[stored_type] >= 0:
				# FLEET-14：原版中文炮名（MAIN 0x3D52E 起），不用现代“火炮类型N”。
				var option: MenuOption = MenuOption.make(
					stored_type - 1, InformationText.main(InformationText.CANNON_NAMES[stored_type])
				)
				option.cells = stats_cells(desc, stored_type)
				options.append(option)
				shown_prices[option.value] = unit_prices[stored_type]
		var menu: MenuSpec = MenuSpec.make(&"fleet.cannon", options)
		menu.context["ship_uid"] = ship_uid
		menu.context["unit_prices"] = shown_prices
		var choice: Choice = await cursor.choose(ctx, menu)
		if choice.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var cannon_type: int = choice.value + 1
		if not unit_prices.has(cannon_type) or cannon_type < 1 or cannon_type > 7:
			continue
		var capacity: int = (
			ship.cannon_capacity - (desc.cannons if desc.cannon_type == cannon_type else 0)
		)
		var unit_price: int = unit_prices[cannon_type]
		if capacity <= 0 or unit_price < 0:
			continue
		var old_count: int = desc.cannons
		var same_type: bool = desc.cannon_type == cannon_type
		var new_name: TextRef = InformationText.main(InformationText.CANNON_NAMES[cannon_type])
		var old_note: TextRef = _old_note(desc, same_type)
		var result_line: Callable = func(count: int) -> TextRef:
			return _after(new_name, count + (old_count if same_type else 0))
		# A3 船-14（主导 11-21 终版）：问句由工匠在对白框说，数量卡收成紧凑卡（同酒-04、银行：只留减加、滑条，
		# 不画四个步进钮、不写操作说明）；换型时“原有 ×× 门将全部替换”作红字写在“改装后”下面。
		# 原版工匠台词“装多少门炮？”（原文优先，挂工匠名牌）：MESSAGE 271（0x2248），与 272 装炮报价
		# “装{炮}{N}门要用{金额}枚金币”相邻成对；调用地址未在研究合同中登记（主导 11-21 查过研究包）。
		await ctx.ui.append_text(TextRef.of(ASK))
		var warn: Array[Array] = []
		if old_count > 0 and not same_type:
			warn.append([null, old_note, true])
		var quantity: Choice = await ctx.ui.input_number(
			_with_note(old_note, TextRef.ui("fleet.cannon_count")),
			0,
			capacity,
			0,
			-1,
			null,
			new_name,
			_have(desc),
			result_line,
			warn
		)
		if quantity.cancelled or quantity.value <= 0 or quantity.value > capacity:
			continue
		var price: int = unit_price * quantity.value
		if not ctx.services.economy.can_pay(price):
			continue
		var after: TextRef = result_line.call(quantity.value)
		var card: ConfirmCardSpec = ConfirmCardSpec.quote(ctx.services.economy, "cannon", price)
		card.title_text = after
		if old_count > 0 and not same_type:
			card.kicker = old_note
			card.default_no = true
		var question: TextRef = TextRef.ui("fleet.cannon_price", [price])
		if old_count > 0:
			question = _with_note(old_note, _with_note(after, question))
		var confirmed: Choice = await ctx.ui.confirm(question, card)
		if confirmed.cancelled or confirmed.value == 0:
			continue
		ctx.services.economy.add_money(-price, &"fleet.cannon")
		fleet.set_cannon(ship_uid, cannon_type, quantity.value)
		# 用户 11-26 成交卡铺开：只通知；门数写本次装的。
		(
			ctx
			. events
			. emit(
				&"shipyard.cannons_fitted",
				{
					"name": InformationText.ship_name(ship),
					"label": new_name,
					"count": quantity.value,
					"money": price,
				}
			)
		)
	return FlowResult.make()


## 现有火炮；没装炮时为 null。
## RC-271（便利信息，不改数值）：炮名后分列写射程、威力（原版炮表 CombatCoefficients，每门），各带与现装
## 炮的增减，增减拆成标记一列（多 ▲、少 ▼）、差值一列（用户 11-10：上下对齐），相同时两格都空着占位；
## 最后一列“现装”写这一型现有门数（A3 船-14：始终有这一列，没装写“—”）。船上没炮时不比较。
static func stats_cells(desc: FleetShip, cannon_type: int) -> Array[TextRef]:
	var reach: int = CombatCoefficients.RANGES[cannon_type & 7]
	var power: int = CombatCoefficients.STRENGTHS[cannon_type & 7]
	var current: int = desc.cannon_type & 7 if desc.cannons > 0 else 0
	var compare: bool = current != 0 and current != cannon_type
	var reach_delta: int = reach - CombatCoefficients.RANGES[current] if compare else 0
	var power_delta: int = power - CombatCoefficients.STRENGTHS[current] if compare else 0
	# A3 船-14（主导 11-21 终版）：末列“现装”始终显示，写船上这一型的门数，没装这一型写“—”。
	var installed: TextRef = (
		TextRef.ui("fleet.cannon_value", [desc.cannons])
		if current == cannon_type
		else TextRef.ui("fleet.cannon_none")
	)
	return [
		TextRef.ui("fleet.cannon_value", [reach]),
		_mark(reach_delta),
		_delta(reach_delta),
		TextRef.ui("fleet.cannon_value", [power]),
		_mark(power_delta),
		_delta(power_delta),
		installed,
	]


## 增减标记列：多 ▲、少 ▼，相同空着。
static func _mark(difference: int) -> TextRef:
	if difference > 0:
		return TextRef.ui("fleet.cannon_mark_up")
	if difference < 0:
		return TextRef.ui("fleet.cannon_mark_down")
	return TextRef.ui("fleet.cannon_same")


## 增减差值列（只写数，右对齐）；相同空着。
static func _delta(difference: int) -> TextRef:
	if difference > 0:
		return TextRef.ui("fleet.cannon_up", [difference])
	if difference < 0:
		return TextRef.ui("fleet.cannon_down", [-difference])
	return TextRef.ui("fleet.cannon_same")


static func _have(desc: FleetShip) -> TextRef:
	if desc.cannons <= 0:
		return null
	var name: TextRef = InformationText.main(InformationText.CANNON_NAMES[desc.cannon_type])
	return TextRef.ui("fleet.cannon_have", [name, desc.cannons])


## 问句前的说明：换型写原炮全部替换，同型写现有门数，没装炮时为 null。
static func _old_note(desc: FleetShip, same_type: bool) -> TextRef:
	if desc.cannons <= 0 or same_type:
		return _have(desc)
	var name: TextRef = InformationText.main(InformationText.CANNON_NAMES[desc.cannon_type])
	return TextRef.ui("fleet.cannon_replace", [name, desc.cannons])


static func _after(name: TextRef, total: int) -> TextRef:
	return TextRef.ui("fleet.cannon_after", [name, total])


static func _with_note(note: TextRef, question: TextRef) -> TextRef:
	return question if note == null else TextRef.ui("fleet.cannon_note", [note, question])
