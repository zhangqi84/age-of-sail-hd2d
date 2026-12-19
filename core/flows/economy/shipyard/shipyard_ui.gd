# MOD06:SHIPYARD共用列表/报价协议；原号作为UI参数，K15负责中文版资源装配。
class_name ShipyardUi
extends RefCounted

## 契约 29（portrait-callsites.md）：307FF 旗舰确认、31275/312A8 卖船前确认由参谋（副官优先）说；
## 311F2/313A4/3151A/31764 金币不够由参谋（会计优先）说。印完即关窗。
const MATE_MESSAGES: Array[int] = [209, 211, 212]
const ACCOUNTANT_MESSAGES: Array[int] = [207]
## A3 ⑧：这些选船菜单走名单＋船况卡；酒馆分水手、城市侧栏的选船仍是文字菜单。
const CARD_MENUS: Array[StringName] = [
	&"shipyard.repair.ship",
	&"shipyard.sell.ship",
	&"shipyard.sell.flagship",
	&"shipyard.remodel.ship",
	&"shipyard.cargo.ship",
	&"shipyard.exchange",
	# A3 酒-06（分镜 4.7）：酒馆招募分配、解雇的选船也用名单＋船况卡（定稿帧 13）。
	&"pub.crew.ship",
	# A3 码-05：码头船坞寄存、取回、交换的选船。
	&"harbor.moor.ship",
]
## 提示条上“选这一行”的动作名（根菜单命令名）；没列的用通用“确认”。
const PICK_WORDS: Dictionary = {
	&"shipyard.repair.ship": "facility.shipyard.repair",
	&"shipyard.sell.ship": "facility.shipyard.sell",
	&"shipyard.remodel.ship": "facility.shipyard.remodel",
}


static func message(ctx: FlowContext, code: int, args: Array = []) -> void:
	var advisor: bool = _advisor(ctx, code)
	await ctx.ui.show_text(TextRef.ui("shipyard.message", [code] + args))
	if advisor:
		DialogPortrait.close(ctx)


## note：原版问句之前单独一框的说明（现代新增，例如 RC-083 改造舱室要拆炮时）；null 时同原版。
## 说明是旁白、问句是开口，分两框（RC-165，主导 11-02）；文字框不取随机，不影响原版随机顺序。
static func confirm(
	ctx: FlowContext,
	code: int,
	args: Array = [],
	note: TextRef = null,
	card: ConfirmCardSpec = null
) -> bool:
	var advisor: bool = _advisor(ctx, code)
	if note != null:
		await ctx.ui.show_text(note)
	var answer: Choice = await ctx.ui.confirm(TextRef.ui("shipyard.confirm", [code] + args), card)
	if advisor:
		DialogPortrait.close(ctx)
	return not answer.cancelled and answer.value == 1


## RC-156 单件画面（ui-hd2d.md §6.6.1，用户 10-31 选 C）：取代原版选型列表 0x8E/0x8F 加面板 30130、
## 老板念船型介绍（DS:B2C0[船型] → MESSAGE 168..）与“造/买这条船吗”（253/193）三步，一屏翻页作答。
## types 为各页船型，stock_nos 为二手库存原槽号 +1（新造全 0）；返回选“是”那页的下标，取消为 -1。
## 选“否”与取消一样退出（原版“否”回列表、再取消离开，两步并为一步，线 6 10-31 定）；
## 想换船用翻页。价格提前显示见 DEC-SHIPYARD-PRICE-FIRST，公式不变。
static func browse(
	ctx: FlowContext,
	types: Array[int],
	stock_nos: Array[int],
	port_id: int,
	new_ship: bool,
	initial_page: int = 0
) -> int:
	var page: int = clampi(initial_page, 0, maxi(0, types.size() - 1))
	while not types.is_empty():
		var definition: ShipTypeDef = ctx.data.ship_type(types[page])
		var spec: ShipDetailSpec = ShipDetailSpec.make_detail(
			definition.name, page + 1, types.size()
		)
		spec.ship_type = definition.id
		spec.stock_no = stock_nos[page]
		# RC-219：新造写材料 0 的耐久，与同页材料 0 报价同一口径（原版 30130 写船型基础耐久，比实得高，
		# 用户 11-03 选只改显示）；二手（dx=1）两数都是 used_durability，与 prepare_ship 一致。
		var durability: int = (
			ShipyardRules.durability(definition.base_durability, 0)
			if new_ship
			else ShipyardRules.used_durability(definition.base_durability)
		)
		spec.durability = durability
		spec.durability_max = durability
		spec.crew_min = definition.min_crew
		spec.crew_max = definition.max_crew_count()
		spec.cargo = definition.capacity
		spec.cannons = definition.cannon_slots
		# RC-410：按船型数据判定，不写死 ID（暴风雨伤害见 WeatherRules.storm_damage）。
		spec.storm_prone = not definition.template_navigation_condition_64
		spec.price = ShipyardRules.quote(
			definition.base_price_units,
			0,
			ShipyardRules.market_mean(ctx.state.port(port_id)),
			new_ship
		)
		if not new_ship:
			spec.build_days = _build_days(ctx, definition, ctx.state.port(port_id))
		if not definition.description_text_id.is_empty():
			spec.intro = TextRef.of(StringName(definition.description_text_id))
		spec.question = TextRef.ui("shipyard.confirm", [253 if new_ship else 193])
		var choice: Choice = await ctx.ui.choose(spec)
		if choice.cancelled or choice.value == ShipDetailSpec.NO:
			return -1
		match choice.value:
			ShipDetailSpec.YES:
				return page
			ShipDetailSpec.PREV:
				page = posmod(page - 1, types.size())
			ShipDetailSpec.NEXT:
				page = posmod(page + 1, types.size())
	return -1


## RC-219：本港新造这种船要等的天数，算法同 ShipyardNewFlow 下单；本港造不了时为 -1。
static func _build_days(ctx: FlowContext, definition: ShipTypeDef, port: PortState) -> int:
	if (
		definition.id not in ctx.data.build_models(port.id, port.ship_stock_selector)
		or definition.industry_requirement_factor * 10 > port.industry
	):
		return -1
	return ShipyardRules.build_days(definition.base_durability, port.industry)


static func _advisor(ctx: FlowContext, code: int) -> bool:
	if code in MATE_MESSAGES:
		DialogPortrait.show_advisor(ctx)
	elif code in ACCOUNTANT_MESSAGES:
		DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
	else:
		return false
	return true


## focus_uid：名单打开时预选这条船（RC-239 修理回选船停在刚点的船）；-1 为第一条。
static func pick_ship(
	ctx: FlowContext,
	key: StringName,
	exclude_uid: int = -1,
	values: Dictionary = {},
	focus_uid: int = -1,
	cursor: MenuSpec.Cursor = null
) -> Choice:
	var options: Array[MenuOption] = ship_options(ctx, exclude_uid)
	if options.is_empty():
		var empty: Choice = Choice.answer(0)
		empty.cancelled = true
		return empty
	if key in CARD_MENUS:
		var spec: PickListSpec = _ship_list(ctx, key, options, values)
		spec.focus_value = focus_uid
		# RC-239：修理选船后名单与船况卡留着，“这船没有毛病”提示期间仍看得到点的是哪条船。
		# A3 船-11（定稿帧 22）：卖船清单卡出来时名单留在卡后面。
		spec.hold_after_pick = (
			key in [&"shipyard.repair.ship", &"shipyard.sell.ship", &"shipyard.sell.flagship"]
		)
		if cursor != null:
			return await cursor.choose(ctx, spec)
		return await ctx.ui.choose(spec)
	var menu: MenuSpec = MenuSpec.make(key, options)
	menu.initial_focus = focus_uid
	if cursor != null:
		return await cursor.choose(ctx, menu)
	return await ctx.ui.choose(menu)


## 选船菜单的选项（活动船，与 pick_ship 同序、同值）。
static func ship_options(ctx: FlowContext, exclude_uid: int = -1) -> Array[MenuOption]:
	var options: Array[MenuOption] = []
	for desc: FleetShip in SupplyRules.active(ctx.state):
		if desc.ship_uid != exclude_uid:
			options.append(
				MenuOption.make(desc.ship_uid, TextRef.ui("fleet.ship", [desc.ship_uid]))
			)
	return options


## A3 舰-07：把选船名单＋船况卡填进 into（积载工作台），作答与 pick_ship 相同。
static func fill_ship_list(
	ctx: FlowContext, key: StringName, into: PickListSpec, focus_uid: int = -1
) -> void:
	_ship_list(ctx, key, ship_options(ctx), {}, into)
	into.focus_value = focus_uid


## A3 ⑧ 定稿帧 13：造船厂里的选船是名单＋船况卡（PickListSpec，detail=&"ship"）。行上写船型、耐久条，
## values 给的行尾数值（修理费、收购价；修理费 0 写“完好”）；船况卡读行里的只读字段。作答与文字菜单相同。
## 码头船坞等设施外调用的名单＋船况卡（同 _ship_list，不带行尾数值）。
static func ship_list(
	ctx: FlowContext, key: StringName, options: Array[MenuOption]
) -> PickListSpec:
	return _ship_list(ctx, key, options, {})


## into 给了就填进这个说明（积载工作台 CargoBoardSpec 借用同一份名单＋船况卡），否则新建。
static func _ship_list(
	ctx: FlowContext,
	key: StringName,
	options: Array[MenuOption],
	values: Dictionary,
	into: PickListSpec = null
) -> PickListSpec:
	var spec: PickListSpec = into
	if spec == null:
		spec = PickListSpec.make_pick(key, options, &"ship")
	else:
		spec.id = key
		spec.options = options
		spec.detail = &"ship"
	spec.hint_move = TextRef.ui("shipyard.pick.move")
	if PICK_WORDS.has(key):
		var word: String = PICK_WORDS[key]
		spec.hint_pick = TextRef.ui(word)
	for option: MenuOption in options:
		var desc: FleetShip = ctx.services.fleet.descriptor(option.value)
		var ship: Ship = ctx.state.ship(option.value)
		var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id) if ship != null else null
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, option.value)
		var row: Dictionary = {
			"bar": Vector2i(desc.durability, desc.max_durability),
			"ship_type": ship.type_id if ship != null else -1,
			"crew": desc.crew,
			"used_space": TradeRules.used_space(inventory) if inventory != null else 0,
			"cargo_capacity": ship.cargo_capacity if ship != null else 0,
		}
		# 没取名的船名单上的名字就是船型，次行不再写一遍（主导 11-16）。
		var named: bool = ship != null and not ship.custom_name.is_empty()
		if named and definition != null and not definition.name_text_id.is_empty():
			row["sub"] = TextRef.of(StringName(definition.name_text_id))
		if values.has(option.value):
			var amount: int = values[option.value]
			var intact: bool = key == &"shipyard.repair.ship" and amount <= 0
			row["value"] = (
				TextRef.ui("shipyard.repair.intact")
				if intact
				else TextRef.ui("trade.coins", [amount])
			)
			row["muted"] = intact
			if key == &"shipyard.sell.ship":
				# A3 船-11（定稿帧 21）：行尾写“收购 ×× 金币”，船况卡底部分隔线下再写一行收购价。
				row["value"] = TextRef.ui("shipyard.sell.offer", [amount])
				row["total"] = [
					TextRef.ui("shipyard.sell.price"), TextRef.ui("trade.coins", [amount])
				]
		spec.rows.append(row)
	return spec


## 数字取消恢复初价；低价拒绝不付款；接受报价后由调用者紧接提交现金。
## RC-157 中文 30A8D：老板报价 C2h（旧船）/100h（新船，DS:B2F8=1）→ 否则会计 C4h 建议 → 老板 C3h
## “那么，您开价多少？”直接接输入 → 不低于底价则 35Fh“我讲不过你，就 N 枚吧。”并等待 → 30C54 判现金。
## deal：A3 船-05 议价卡的展示数据 {"type_id": 船型, "sub": TextRef 船型下小字, "old_uid": 换购的旧船}；
## 给了就出三钮议价卡（定稿帧 23）：成交＝原版答“是”，还价＝原版答“否”进入议价，算了（取消键）直接退回，
## 不说话、不付款（与 RC-157 取消开价同一处理）。没给时照旧出金额卡。
static func negotiate(
	ctx: FlowContext,
	asking: int,
	credit: int = 0,
	new_ship: bool = false,
	name: TextRef = null,
	deal: Dictionary = {}
) -> FlowResult:
	var economy: EconomyService = ctx.services.economy
	var offer: int = asking
	var card: ConfirmCardSpec = (
		ConfirmCardSpec.quote(economy, "build", asking)
		if name == null
		else ConfirmCardSpec.quote(economy, "goods", asking, [name])
	)
	# 以旧换新抵价：成交后现金把抵价算回来（A3 金额卡）。
	card.money_after += credit
	if not deal.is_empty() and name != null:
		var type_id: int = deal.get("type_id", -1)
		var sub: TextRef = deal.get("sub")
		card = ConfirmCardSpec.deal(economy, name, type_id, sub, asking, credit)
	var answer: Choice = await ctx.ui.confirm(
		TextRef.ui("shipyard.confirm", [256 if new_ship else 194, asking]), card
	)
	if answer.cancelled and not deal.is_empty():
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if answer.value != 1:
		var floor_price: int = ShipyardRules.minimum_offer(asking, economy.hero().charm)
		var accountant: Person = economy.accountant()
		if accountant != null:
			var recommendation: int = floor_price
			if not accountant.skills.has("accounting"):
				recommendation = IntOps.div_trunc(
					floor_price * (95 + ctx.rng.main.roll(10, &"shipyard.accountant")), 100
				)
			# 契约 29（30B99）：会计说 C4h 压价建议，30BD4 关窗。A3 船-05（定稿帧 24）：议价卡出过时
			# 这句留在对白框里、开价卡同屏（追加不等键），开价作答后关窗。
			DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
			var advice: TextRef = TextRef.ui("shipyard.message", [196, recommendation])
			if deal.is_empty():
				await ctx.ui.show_text(advice)
				DialogPortrait.close(ctx)
			else:
				await ctx.ui.append_text(advice)
		var upper: int = maxi(0, mini(IntOps.s32(economy.get_money()) + credit, asking))
		var prompt: TextRef = TextRef.ui("shipyard.message", [195])
		var rows: Array[Array] = []
		if not deal.is_empty():
			var old_uid: int = deal.get("old_uid", -1)
			rows = _offer_rows(asking, credit, old_uid)
		# 中文30BD9..30C00：C3h 印完不等待，直接进数字输入，故作输入框的问句。
		var cash: int = IntOps.s32(economy.get_money()) + credit
		var after: Callable = func(count: int) -> TextRef:
			return TextRef.ui("shipyard.deal.cash_after", [DisplayFormat.purse(cash - count)])
		var number: Choice = await ctx.ui.input_number(
			prompt,
			0,
			upper,
			0,
			-1,
			null,
			prompt if not deal.is_empty() else null,
			null,
			after if not deal.is_empty() else Callable(),
			rows
		)
		if not deal.is_empty():
			DialogPortrait.close(ctx)
		if number.cancelled:
			# RC-157 现代化改动（DEC-MODERNIZE）：原版取消输数恢复原价、照常付款；改为直接退回上一层，
			# 不说话、不付款。真正成交且钱不够时才说 239。
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		offer = number.value
		if offer < floor_price:
			var expelled: bool = ctx.rng.main.roll(5, &"shipyard.low_offer") == 0
			if expelled:
				economy.expel_from_shipyard()
			await message(ctx, 197 if expelled else 198)
			var refusal: FlowResult = FlowResult.make(FlowResult.Kind.CANCELLED)
			refusal.data["shipyard_expelled"] = expelled
			return refusal
		await message(ctx, 863, [offer])
	if IntOps.s32(economy.get_money()) + credit < offer:
		await message(ctx, 239)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	return FlowResult.make(FlowResult.Kind.OK, offer)


## A3 船-05 开价卡（定稿帧 24）：数量框上方两行——要价、换购时的旧船折价（带旧船名）。只影响表现。
static func _offer_rows(asking: int, credit: int, old_uid: int) -> Array[Array]:
	var rows: Array[Array] = [
		[TextRef.ui("shipyard.deal.asking"), TextRef.ui("trade.coins", [asking])]
	]
	if credit > 0 and old_uid >= 0:
		rows.append(
			[
				TextRef.ui("shipyard.deal.credit", [TextRef.ui("fleet.ship", [old_uid])]),
				TextRef.ui("shipyard.deal.credit_value", [credit])
			]
		)
	return rows


static func credit_for(ctx: FlowContext, uid: int, port_id: int) -> int:
	var ship: Ship = ctx.state.ship(uid)
	if ship == null:
		return 0
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	if definition == null:
		return 0
	return ShipyardRules.credit(
		definition.base_price_units,
		ship.material,
		ShipyardRules.market_mean(ctx.state.port(port_id))
	)
