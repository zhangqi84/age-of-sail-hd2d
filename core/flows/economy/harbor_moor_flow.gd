# MOD06:SHIPYARD:PE:mooring-three：逐笔换槽；取消也整理；无费用退款或业务随机。
# 子菜单取消回父，父取消返回OK.value0；LOAD不对新状态执行旧整理。
class_name HarborMoorFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var dialog: HarborDialog = HarborDialog.new(ctx)
	var cursors: Array[MenuSpec.Cursor] = [MenuSpec.Cursor.new(), MenuSpec.Cursor.new()]
	var allowed: bool = false
	for nation: NationState in ctx.state.nations:
		allowed = allowed or nation.capital_port_id == port_id
	if not allowed:
		return dialog.result()
	while dialog.valid():
		var info: Dictionary = MoorRules.cache(ctx.state, port_id)
		var parked_ids: Array = info.parked
		var slots: Array = info.slots
		if not info.valid:
			break
		# A3 码-05（主导 11-20）：店员两句（现有几条、最多保管几条）并成一页对白；原文照旧。
		if not await dialog.show_pair(
			0x114 if not parked_ids.is_empty() else 0x115,
			[parked_ids.size()],
			0x116,
			[slots.size()]
		):
			break
		var options: Array[MenuOption] = []
		for command: int in 3:
			options.append(MenuOption.make(command, TextRef.ui("harbor.moor.command", [command])))
		var choice: Choice = await dialog.choose(&"harbor.moor", options)
		if not dialog.valid():
			break
		if not choice.cancelled and choice.value in [0, 1, 2]:
			await command(ctx, dialog, port_id, choice.value, cursors)
		if not dialog.valid():
			break
		ctx.services.fleet.compact_slots()
		if choice.cancelled or choice.value not in [0, 1, 2]:
			await dialog.show(0x38)
			break
	return dialog.result()


static func command(
	ctx: FlowContext,
	dialog: HarborDialog,
	port: int,
	action: int,
	cursors: Array[MenuSpec.Cursor] = []
) -> void:
	if cursors.is_empty():
		cursors = [MenuSpec.Cursor.new(), MenuSpec.Cursor.new()]
	while dialog.valid():
		var info: Dictionary = MoorRules.cache(ctx.state, port)
		var parked_ids: Array = info.parked
		var slots: Array = info.slots
		var active: Array[int] = []
		for desc: FleetShip in SupplyRules.active(ctx.state):
			var inv: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
			if action != 0 or inv.captain_id != ctx.state.player.hero_id:
				active.append(desc.ship_uid)
		var message: int = 0
		if action == 0:
			if SupplyRules.active(ctx.state).is_empty():
				return
			message = (
				0x117 if active.is_empty() else (0x120 if slots.size() == parked_ids.size() else 0)
			)
		elif parked_ids.is_empty():
			message = 0x11b
		elif action == 1 and SupplyRules.active(ctx.state).size() == info.people:
			message = 0x11d
		elif action == 2 and active.is_empty():
			return
		if message != 0:
			await dialog.show(message)
			return
		var candidates: Array[int] = active
		if action == 1:
			candidates.assign(parked_ids)
		var first: Choice = await pick(dialog, candidates, cursors[0])
		if first.cancelled or not candidates.has(first.value):
			return
		var second: Choice = Choice.answer(-1)
		if action == 2:
			var parked: Array[int] = []
			parked.assign(parked_ids)
			second = await pick(dialog, parked, cursors[1])
			if second.cancelled or not parked.has(second.value):
				return
		var crew: int = IntOps.s16(ShipRules.descriptor(ctx.state, first.value).crew)
		var excess: int = crew
		if action == 2:
			excess -= IntOps.s16(ctx.state.ship(second.value).crew_capacity)
		message = 0x119 if action != 1 and excess > 0 else 0xc9
		if action == 0 and crew != 0:
			message = 0x119
		# A3 码-05：确认改问句卡（有水手要解雇时默认“否”）；问句仍是原台词。
		var card: ConfirmCardSpec = ConfirmCardSpec.question(
			TextRef.ui("harbor.confirm", [message, excess])
		)
		card.default_no = message == 0x119
		if not await dialog.confirm(message, [excess], card):
			continue
		# 船坞短讯（A3 码-05，现代化）：船名在换槽前取。
		var name: Variant = InformationText.ship_name(ctx.state.ship(first.value))
		var other: Variant = (
			InformationText.ship_name(ctx.state.ship(second.value)) if action == 2 else ""
		)
		var committed: bool = false
		match action:
			0:
				committed = ctx.services.fleet.moor_store(first.value, port)
			1:
				committed = ctx.services.fleet.moor_restore(first.value, port)
			2:
				committed = ctx.services.fleet.moor_exchange(first.value, second.value, port)
		if committed:
			ctx.events.emit(&"fleet.ship_moored", {"action": action, "name": name, "other": other})
			var completed_message: int = [0x11a, 0x11e, 0x11f][action]
			await dialog.show(completed_message)
		return


## A3 码-05：选船用名单＋船况卡（同酒馆、造船厂选船，ShipyardUi.CARD_MENUS），作答仍是船 uid。
static func pick(
	dialog: HarborDialog, ids: Array[int], cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
) -> Choice:
	var options: Array[MenuOption] = []
	for uid: int in ids:
		options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", [uid])))
	var choice: Choice = await cursor.choose(
		dialog.ctx, ShipyardUi.ship_list(dialog.ctx, &"harbor.moor.ship", options)
	)
	if not dialog.valid():
		choice.cancelled = true
	return choice
