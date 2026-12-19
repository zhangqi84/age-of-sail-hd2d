# #317 中文246AE：港内MENU27第4项舰船销毁。进入时只数一次活动船；
# 不退款、不抽随机、不推进时间。读档使旧owner失效时立即返回LOAD_REQUESTED。
class_name ScrapShipFlow
extends RefCounted

const MESSAGES: Dictionary = {
	217: "dos-zh:MESSAGE.DAT:byte:00001E24",
	233: "dos-zh:MESSAGE.DAT:byte:00001F52",
	234: "dos-zh:MESSAGE.DAT:byte:00001F6E",
}
const TITLE_OFFSET: int = 0x400
## 确认卡损失图标，顺序同 HarborRules.KINDS。
const LOSS_ICONS: Array[String] = ["water", "food", "materials", "ammunition"]


static func run(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	var fleet: FleetService = ctx.services.fleet
	# 246B8..246D6：恰为1条时印217等键返回，不做退出清理。
	if SupplyRules.active(owner).size() == 1:
		await ctx.ui.show_text(message(217))
		return _finish(ctx, owner)
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while ctx.state == owner:
		var menu: MenuSpec = MenuSpec.make(&"city.sidebar.scrap.ship", candidates(owner, ctx.data))
		menu.title = InformationText.menu(TITLE_OFFSET)
		var answer: Choice = await cursor.choose(ctx, menu)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled:
			break
		var ship: Ship = owner.ship(answer.value)
		var cargo: ShipInventory = ShipRules.inventory(owner, answer.value)
		if ship == null or cargo == null or cargo.captain_id < 0:
			continue
		if cargo.captain_id == owner.player.hero_id:
			await ctx.ui.show_text(message(233))
		else:
			var confirmed: Choice = await ctx.ui.confirm(
				question(owner, ship, cargo), card(owner, ship, cargo)
			)
			if ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if not confirmed.cancelled and confirmed.value == 1:
				# A2 城市 11：结果短讯“已销毁 某某号”；船释放后就取不到名字，先记下。
				var scrapped: Variant = InformationText.listed_ship_name(owner, ship)
				if fleet.release_ship(answer.value):
					ctx.events.emit(&"fleet.ship_scrapped", {"name": scrapped})
				# A2 城市 11（主导 11-18）：销毁到只剩旗舰就没有可销毁的船，自动回人事子菜单（照走退出清理）。
				if SupplyRules.active(owner).size() == 1:
					break
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	# 24702..2472E：原版退出时清“活动但船长FF”的描述；释放的船已不在现代模型中。
	for desc: FleetShip in SupplyRules.active(owner):
		var cargo: ShipInventory = ShipRules.inventory(owner, desc.ship_uid)
		if cargo.captain_id < 0:
			Diagnostics.warn(&"fleet.scrap_captainless_active", {"ship_uid": desc.ship_uid})
	return FlowResult.make()


## 2458A：活动船中有船长（+1B最高位为0）的船，按槽序。
## A2 城市 09（DEC-MODERNIZE，便利信息不改规则）：给了 data 时船名后分列写船型、耐久、水手。
static func candidates(state: GameState, data: GameData = null) -> Array[MenuOption]:
	var options: Array[MenuOption] = []
	for desc: FleetShip in SupplyRules.active(state):
		var cargo: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		if cargo.captain_id >= 0:
			var option: MenuOption = MenuOption.make(
				desc.ship_uid, TextRef.ui("fleet.ship", [desc.ship_uid])
			)
			if data != null:
				option.cells = cells(state, data, desc)
				# A2 城市 09（主导 11-12 定，DEC-MODERNIZE）：主角任船长的旗舰事先灰显并标“旗舰不能销毁”，
				# 取代“选了再提示 233”；规则结果不变（旗舰仍销毁不了），run 里的 233 分支留作兜底。
				if cargo.captain_id == state.player.hero_id:
					option.enabled = false
					option.note = TextRef.ui("fleet.scrap_flagship")
			options.append(option)
	return options


## 船型（原版船型名）、耐久“现值/上限”、水手人数。
static func cells(state: GameState, data: GameData, desc: FleetShip) -> Array[TextRef]:
	var ship: Ship = state.ship(desc.ship_uid)
	var kind: ShipTypeDef = data.ship_type(ship.type_id) if ship != null else null
	var type_name: TextRef = (
		TextRef.of(StringName(kind.name_text_id))
		if kind != null
		else TextRef.ui("fleet.ship_cell.unknown")
	)
	return [
		type_name,
		TextRef.ui("fleet.ship_cell.durability", [desc.durability, desc.max_durability]),
		TextRef.ui("fleet.ship_cell.count", [desc.crew]),
	]


## RC-221：有随船损失（水手、补给、货物）时换成带清单的现代问句，问句放最后，规则不变；
## 什么都没有就只问原版 234。清单每行三项，免得在词中间折行。
static func question(state: GameState, ship: Ship, cargo: ShipInventory) -> TextRef:
	var name: Variant = InformationText.listed_ship_name(state, ship)
	var lost: TextRef = null
	var items: Array[TextRef] = _losses(state, ship, cargo)
	for index: int in items.size():
		var joint: String = "fleet.scrap_break" if index % 3 == 0 else "fleet.scrap_more"
		lost = items[index] if lost == null else TextRef.ui(joint, [lost, items[index]])
	return message(234, [name]) if lost == null else TextRef.ui("fleet.scrap_confirm", [name, lost])


## 账册清单确认卡（用户 11-04 选方向 A）：同一份损失，分项给图标和数值。
static func card(state: GameState, ship: Ship, cargo: ShipInventory) -> ConfirmCardSpec:
	var items: Array[Array] = []
	var desc: FleetShip = ShipRules.descriptor(state, ship.uid)
	if desc != null and desc.crew > 0:
		items.append(
			["crew", TextRef.ui("confirm.crew"), TextRef.ui("confirm.people", [desc.crew])]
		)
	for index: int in HarborRules.KINDS.size():
		var kind: StringName = HarborRules.KINDS[index]
		var amount: int = cargo.get(kind)
		if amount > 0:
			var label: TextRef = TextRef.ui("supply." + kind)
			items.append([LOSS_ICONS[index], label, TextRef.ui("confirm.count", [amount])])
	var goods: int = _goods(cargo)
	if goods > 0:
		var value: TextRef = TextRef.ui("confirm.count", [goods])
		items.append(["cargo", TextRef.ui("confirm.cargo"), value])
	return ConfirmCardSpec.make_loss(InformationText.listed_ship_name(state, ship), items)


static func _losses(state: GameState, ship: Ship, cargo: ShipInventory) -> Array[TextRef]:
	var items: Array[TextRef] = []
	var desc: FleetShip = ShipRules.descriptor(state, ship.uid)
	if desc != null and desc.crew > 0:
		items.append(TextRef.ui("fleet.scrap_crew", [desc.crew]))
	for kind: StringName in HarborRules.KINDS:
		var amount: int = cargo.get(kind)
		if amount > 0:
			items.append(TextRef.ui("fleet.scrap_item", [TextRef.ui("supply." + kind), amount]))
	var goods: int = _goods(cargo)
	if goods > 0:
		items.append(TextRef.ui("fleet.scrap_cargo", [goods]))
	return items


static func _goods(cargo: ShipInventory) -> int:
	var goods: int = 0
	for index: int in cargo.cargo_amounts.size():
		if cargo.cargo_goods_ids[index] >= 0:
			goods += cargo.cargo_amounts[index]
	return goods


static func message(code: int, args: Array = []) -> TextRef:
	var identifier: String = MESSAGES[code]
	return TextRef.of(StringName(identifier), args)


static func _finish(ctx: FlowContext, owner: GameState) -> FlowResult:
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make()
