# #145 中文 MAIN.EXE SHA5854c3fc…，2EC4C共用父流程；不推进时间/海战行动。
class_name ItemUseFlow
extends RefCounted

## #320 测量仪器所用原消息（中文MESSAGE.DAT稳定ID）。
const MEASURE_MESSAGES: Dictionary = {
	126: "dos-zh:MESSAGE.DAT:byte:00001455",
	127: "dos-zh:MESSAGE.DAT:byte:0000145E",
	128: "dos-zh:MESSAGE.DAT:byte:00001467",
	129: "dos-zh:MESSAGE.DAT:byte:00001470",
	755: "dos-zh:MESSAGE.DAT:byte:000055B1",
	756: "dos-zh:MESSAGE.DAT:byte:000055C4",
	757: "dos-zh:MESSAGE.DAT:byte:000055DF",
	758: "dos-zh:MESSAGE.DAT:byte:000055F4",
	759: "dos-zh:MESSAGE.DAT:byte:00005619",
	760: "dos-zh:MESSAGE.DAT:byte:00005642",
	761: "dos-zh:MESSAGE.DAT:byte:00005654",
}


static func run(ctx: FlowContext, world: WorldService) -> FlowResult:
	var services: Services = ctx.services
	var clock: Calendar = ctx.state.calendar
	var calendar: CalendarService = services.calendar
	var fleet: FleetService = services.fleet
	var economy: EconomyService = services.economy
	while (
		world.owns(ctx, services, clock, calendar)
		and services.fleet == fleet
		and services.economy == economy
	):
		var choice: Choice = await ctx.ui.choose(picker(ctx))
		if (
			not world.owns(ctx, services, clock, calendar)
			or services.fleet != fleet
			or services.economy != economy
		):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if choice.cancelled:
			return FlowResult.make()
		var slot: int = choice.value
		if slot < 0 or slot >= ctx.state.party.item_ids.size():
			continue
		var id: int = ctx.state.party.item_ids[slot]
		var item: ItemState = ItemUseRules.item_state(ctx.state, id)
		var definition: ItemDef = ctx.data.item(id) if id >= 0 else null
		if item == null or definition == null:
			continue
		# #148批准6226925915：2EC57..2EC72详情和MENU33同次选择，没有额外等键。
		var in_port: bool = ctx.state.world.current_port_id != -1
		var fields: Array[Dictionary] = detail_fields(ctx, definition, item)
		var key: StringName = ctx.data.key_of(&"items", definition.id)
		choice = await ctx.ui.choose(action_menu(definition, fields, in_port, key))
		if (
			not world.owns(ctx, services, clock, calendar)
			or services.fleet != fleet
			or services.economy != economy
		):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if choice.cancelled:
			continue
		var result: FlowResult = FlowResult.make()
		if choice.value == 0:
			result = await _equip(ctx, world, definition, item)
		elif choice.value == 1:
			var blocked: TextRef = ItemUseRules.use_refusal(definition.category, key, in_port)
			if blocked != null:
				# 灰项不会回答；这里是兜底（旧存档、别的皮肤直接回答 1 时照原版出拒绝文本）。
				var dialog: WorldDialog = WorldDialog.new(ctx, world)
				await ctx.ui.show_text(blocked)
				result = dialog.result()
			else:
				result = await _use_dispatch(ctx, world, definition, item)
		if result.kind != FlowResult.Kind.OK:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func _use_dispatch(
	ctx: FlowContext, world: WorldService, definition: ItemDef, item: ItemState
) -> FlowResult:
	match ItemUseRules.action(definition.category):
		&"measure":
			return await _measure(ctx, world, item)
		&"map":
			return await _map(ctx, world, item)
	return await _use(ctx, world, definition)


## 18346构造WORD列表；现代选择值保留槽位，重复ID仍各占一行。
static func picker(ctx: FlowContext) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.pick"
	spec.title = TextRef.ui("item.inventory")
	spec.empty_text = TextRef.ui("item.none")
	spec.columns = [
		TextRef.ui("item.name"), TextRef.ui("item.category"), TextRef.ui("item.equipped")
	]
	for slot: int in ctx.state.party.item_ids.size():
		var id: int = ctx.state.party.item_ids[slot]
		if id < 0:
			continue
		var definition: ItemDef = ctx.data.item(id)
		var item: ItemState = ItemUseRules.item_state(ctx.state, id)
		if definition == null or item == null:
			Diagnostics.warn(&"item.reference_missing", {"id": id})
			continue
		spec.options.append(MenuOption.make(slot, definition.name))
		spec.cells.append(
			[
				definition.name,
				ItemUseRules.category_text(definition.category),
				ItemUseRules.main_text(0x4843d) if item.equipped else TextRef.ui("item.empty")
			]
		)
		var grade_ref: TextRef = null
		if definition.category <= 3 or definition.category == 6:
			var index: int = ItemUseRules.grade(definition.category, item.rating_or_discovery)
			var offset: int = 0x4845a if definition.category == 6 else 0x4844a
			grade_ref = ItemUseRules.main_text(offset, [ItemUseRules.grade_text(index)])
		(
			spec
			. row_metadata
			. append(
				{
					"item_id": id,
					"slot": slot,
					"equipped": item.equipped,
					"grade": grade_ref,
					"category": definition.category,
					# A2 城市 14：港内随身物卡片的实物图（item.id_<id>，再退 item.sel_<image_selector>）。
					"image_selector": definition.image_selector,
					# A2 城市 14（主导 11-12）：右栏写道具说明——现代改写键 item.desc.<key> 优先（表现层判有无），
					# 否则原版 ITEM.MES 描述（同交易柜台；原版无描述的项为 null）。
					"desc_key": "item.desc." + definition.key,
					"desc": original_description(definition.key),
				}
			)
		)
	return spec


## ITEM.MES 每项 91h 的原版描述；非原版道具或原版无描述（同 TradeDeskRows.NO_ORIGINAL_DESC）时为 null。
static func original_description(key: String) -> TextRef:
	if not key.begins_with("original:item:"):
		return null
	var ordinal: int = key.trim_prefix("original:item:").to_int()
	if TradeDeskRows.NO_ORIGINAL_DESC.has(ordinal):
		return null
	return TextRef.of(StringName("dos-zh:ITEM.MES:byte:%08X" % (ordinal * 0x91)))


## 2E540..2E697：名称/类别/佩戴，武器或甲等级，ITEM.MES每项91h描述。
static func detail_fields(
	ctx: FlowContext, definition: ItemDef, item: ItemState
) -> Array[Dictionary]:
	var fields: Array[Dictionary] = [
		_field("name", definition.name),
		_field("category", ItemUseRules.category_text(definition.category)),
		_field(
			"equipped",
			ItemUseRules.main_text(0x4843d) if item.equipped else TextRef.ui("item.empty")
		)
	]
	if definition.category <= 3 or definition.category == 6:
		var index: int = ItemUseRules.grade(definition.category, item.rating_or_discovery)
		var offset: int = 0x4845a if definition.category == 6 else 0x4844a
		fields.append(
			_field("grade", ItemUseRules.main_text(offset, [ItemUseRules.grade_text(index)]))
		)
	var key: String = String(ctx.data.key_of(&"items", item.id))
	var description: TextRef = TextRef.ui("item.description_unverified")
	if key.begins_with("original:item:"):
		var ordinal: int = key.trim_prefix("original:item:").to_int()
		description = TextRef.of(StringName("dos-zh:ITEM.MES:byte:%08X" % (ordinal * 0x91)))
	fields.append(_field("description", description))
	return fields


## A2 城市 14：选了必被拒的动作预先置灰，hint 写同一条拒绝文本（ItemUseRules 同源）。
static func action_menu(
	definition: ItemDef, fields: Array[Dictionary], in_port: bool = false, key: StringName = &""
) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.action"
	var reasons: Array[TextRef] = [
		ItemUseRules.equip_refusal(definition.category),
		ItemUseRules.use_refusal(definition.category, key, in_port)
	]
	var labels: Array[StringName] = [
		&"dos-zh:MENU.DAT:byte:0000051B", &"dos-zh:MENU.DAT:byte:00000522"
	]
	for value: int in labels.size():
		var option: MenuOption = MenuOption.make(value, TextRef.of(labels[value]))
		if reasons[value] != null:
			option.enabled = false
			option.hint.assign([reasons[value]])
		spec.options.append(option)
	spec.title = definition.name
	spec.fields = fields
	return spec


## 2E725/2E743：装备反馈等键完成后才写；取消/读档不向替换状态提交。
static func _equip(
	ctx: FlowContext, world: WorldService, definition: ItemDef, item: ItemState
) -> FlowResult:
	var services: Services = ctx.services
	var clock: Calendar = ctx.state.calendar
	var calendar: CalendarService = services.calendar
	var fleet: FleetService = services.fleet
	var blocked: TextRef = ItemUseRules.equip_refusal(definition.category)
	var allowed: bool = blocked == null
	var text: TextRef = blocked
	if allowed:
		text = ItemUseRules.main_text(0x4847f if item.equipped else 0x4848a)
	await ctx.ui.show_text(text)
	if not world.owns(ctx, services, clock, calendar) or services.fleet != fleet:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if allowed and fleet != null:
		fleet.equip_item(item.id)
	return FlowResult.make()


## 2EA08：应急效果先于等键，首同ID扣除在等键返回之后；其他类别不扣除。
static func _use(ctx: FlowContext, world: WorldService, definition: ItemDef) -> FlowResult:
	var services: Services = ctx.services
	var clock: Calendar = ctx.state.calendar
	var calendar: CalendarService = services.calendar
	var economy: EconomyService = services.economy
	var action: StringName = ItemUseRules.action(definition.category)
	var effect: StringName = ItemUseRules.effect(ctx.data.key_of(&"items", definition.id))
	var text: TextRef = ItemUseRules.refusal(definition.category)
	if action == &"emergency" and economy == null:
		Diagnostics.error(&"item.remove_unwired")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if action == &"aid":
		text = _aid_text(ctx, effect, text)
	elif action == &"emergency":
		# 现代化改动（DEC-MODERNIZE，RC-218）：没有对应病症时先问，答否不扣道具；答是照原版扣除。
		# A2 城市 15（主导 11-20 定）：只在用了白费时问；HD 皮肤出带道具图的纯问句羊皮纸卡，默认焦点“否”，
		# 不写“剩余 N 个”等副行（用户 11-12：只留问句和按钮）。
		var warning: String = _no_target_text(ctx, effect)
		if not warning.is_empty():
			var question: TextRef = TextRef.ui(warning, [definition.name])
			var sure: Choice = await ctx.ui.confirm(question, item_card(question, definition))
			if not world.owns(ctx, services, clock, calendar) or services.economy != economy:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if sure.cancelled or sure.value != 1:
				return FlowResult.make()
		text = _emergency_text(ctx, effect, text)
		if effect in [&"rat_poison", &"balm", &"lime_juice"]:
			# 原文绘制与490B等待在show_text合并；业务写入必须位于await边界之前。
			world.apply_cure(effect, ctx.rng.main)
	await ctx.ui.show_text(text)
	if not world.owns(ctx, services, clock, calendar) or services.economy != economy:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if action == &"emergency":
		if economy == null:
			Diagnostics.error(&"item.remove_unwired")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		economy.remove_first_carried_item(definition.id)
	return FlowResult.make()


## #320 中文2EAA5..2EBEC：在港756；主角或所选同伴会测量则误差0，否则主角自测并R100+1。
static func _measure(ctx: FlowContext, world: WorldService, item: ItemState) -> FlowResult:
	var dialog: WorldDialog = WorldDialog.new(ctx, world)
	var hero: Person = ctx.services.economy.hero() if ctx.services.economy != null else null
	var fleet: Fleet = ctx.state.player_fleet()
	if hero == null or fleet == null or item.rating_or_discovery <= 0:
		world.warn_once(&"item.measure_context_missing")
		return FlowResult.make()
	var error: int = 0
	if not hero.skills.has("survey"):
		await ctx.ui.show_text(_message(757))
		if not dialog.valid():
			return dialog.result()
		var found: bool = await _pick_surveyor(ctx, dialog)
		if not dialog.valid():
			return dialog.result()
		if not found:
			var own: bool = hero.national_command_modifier
			await ctx.ui.show_text(
				ItemUseRules.concat(_message(758 if own else 759), _message(760 if own else 761))
			)
			if not dialog.valid():
				return dialog.result()
			error = ctx.rng.main.roll(100, &"world.item.measure_error") + 1
	var reading: Dictionary = ItemUseRules.measure_reading(
		Vector2i(fleet.world_x, fleet.world_y), item.rating_or_discovery, error
	)
	var lat_message: int = reading["latitude_message"]
	var lon_message: int = reading["longitude_message"]
	await ctx.ui.show_text(
		ItemUseRules.concat(
			_message(lat_message, [reading["latitude"]]),
			_message(lon_message, [reading["longitude"]])
		)
	)
	return dialog.result()


## 中文2EA52..2EAA4：按名册槽序选人，不会测量则755后重选；取消或名册为空返回false。
static func _pick_surveyor(ctx: FlowContext, dialog: WorldDialog) -> bool:
	while dialog.valid():
		var options: Array[MenuOption] = []
		for person: Person in RosterRules.members(ctx.state):
			options.append(MenuOption.make(person.id, InformationText.person_name(person)))
		if options.is_empty():
			return false
		var choice: Choice = await dialog.choose(&"item.measure.person", options)
		if choice.cancelled:
			return false
		var person: Person = ctx.state.person(choice.value)
		if person != null and person.skills.has("survey"):
			return true
		await ctx.ui.show_text(_message(755))
	return false


## #320 中文22F76..231AE：只显示宝图地点所在2×2世界图块并等键；不改测绘、不抽随机。
static func _map(ctx: FlowContext, world: WorldService, item: ItemState) -> FlowResult:
	var dialog: WorldDialog = WorldDialog.new(ctx, world)
	var site: DiscoveryDef = ctx.data.discovery(item.rating_or_discovery)
	if site == null:
		world.warn_once(&"item.map_site_missing")
		return FlowResult.make()
	var origin: Vector2i = ItemUseRules.map_fragment_origin(Vector2i(site.world_x, site.world_y))
	ctx.events.emit(
		&"world.map_fragment",
		{"item_id": item.id, "site_id": site.id, "column": origin.x, "row": origin.y}
	)
	await ctx.ui.wait_continue()
	return dialog.result()


## 中文2A5B4（2fd9:5624）：港口经纬度“北纬N度西经M度”。与测量读数同式，但不量化、无误差
## （rating 1、error 0），先纬后经，用 MESSAGE 126..129。宝物任务线索（0x258 后）与酒馆请客
## 提示（600 后）共用；只读，不抽随机。港口不存在时返回 null。
static func port_reading(ctx: FlowContext, port_id: int) -> TextRef:
	var port: PortDef = ctx.data.port(port_id)
	if port == null:
		return null
	var reading: Dictionary = ItemUseRules.measure_reading(
		Vector2i(port.world_x, port.world_y), 1, 0
	)
	var lat_message: int = reading["latitude_message"]
	var lon_message: int = reading["longitude_message"]
	return ItemUseRules.concat(
		_message(lat_message, [reading["latitude"]]), _message(lon_message, [reading["longitude"]])
	)


static func _message(code: int, args: Array = []) -> TextRef:
	var identifier: String = MEASURE_MESSAGES[code]
	return TextRef.of(StringName(identifier), args)


static func _aid_text(ctx: FlowContext, effect: StringName, fallback: TextRef) -> TextRef:
	if effect == &"watch":
		var clock: Vector2i = ItemUseRules.watch_time(ctx.state.calendar.tick)
		var hours: TextRef = ItemUseRules.main_text(0x484bb, [clock.x])
		return (
			hours
			if clock.y == 0
			else ItemUseRules.concat(
				hours, ItemUseRules.main_text(0x484c0, [IntOps.div_trunc(clock.y, 10)])
			)
		)
	if effect == &"far_see":
		return ItemUseRules.main_text(0x484c6)
	if effect == &"cat":
		return ItemUseRules.main_text(0x484d5)
	return fallback


## 香油没有暴风时仍有 balm_days 效果，不算白用，不问。
## 道具确认卡：纯问句卡，左侧放道具实物图（item.id_<id>，缺图退 item.sel_<image_selector>），默认焦点“否”。
static func item_card(question: TextRef, definition: ItemDef) -> ConfirmCardSpec:
	var card: ConfirmCardSpec = ConfirmCardSpec.question(
		question, StringName("item.id_%d" % definition.id)
	)
	card.badge_fallback = StringName("item.sel_%d" % definition.image_selector)
	card.default_no = true
	return card


static func _no_target_text(ctx: FlowContext, effect: StringName) -> String:
	if effect == &"rat_poison" and not ctx.state.voyage.rats:
		return "item.no_target.rats"
	if effect == &"lime_juice" and not ctx.state.voyage.scurvy:
		return "item.no_target.scurvy"
	return ""


static func _emergency_text(ctx: FlowContext, effect: StringName, fallback: TextRef) -> TextRef:
	match effect:
		&"rat_poison":
			return ItemUseRules.main_text(0x484dc if ctx.state.voyage.rats else 0x484e9)
		&"balm":
			if ctx.state.voyage.anomaly != 1:
				return ItemUseRules.main_text(0x48532)
			var tick: int = ctx.state.calendar.tick
			return ItemUseRules.main_text(0x48519 if tick >= 12 and tick < 60 else 0x48500)
		&"lime_juice":
			return ItemUseRules.main_text(0x48549 if ctx.state.voyage.scurvy else 0x48558)
	return fallback


static func _field(key: String, value: TextRef) -> Dictionary:
	return {"label": TextRef.ui("item." + key), "value": value}
