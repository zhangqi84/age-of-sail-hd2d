# SH-PUB-OWNER：中文31EB8/2B34F/2B446；非SNR opcode，原生走main。
class_name TaskNativeFlow
extends RefCounted

## SNR0 第 5 章第 0 节 13 号港银行（选择器 8）讨债接手入口。
const DEBT_ENTRY: String = "dos-zh:SNR0.DAT:event:00001146"


static func matches(ctx: FlowContext, person_id: int, drinking: bool = false) -> bool:
	if ctx.state.story.public_phase & 255 == 0:
		return false
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var mode: int = TaskRules.number(bank, 6)
	var target: int = original(ctx, "person", IntOps.u8(TaskRules.number(bank, 17)))
	return (
		target == person_id
		and (
			(mode == 11 and (not drinking or TaskRules.number(bank, 18) != 0))
			or (mode == 5 and TaskRules.number(bank, 18) != 0)
		)
	)


static func original(ctx: FlowContext, kind: String, id: int) -> int:
	return ctx.data.id_of(StringName("original:%s:%d" % [kind, id]))


static func original_port(ctx: FlowContext, id: int) -> int:
	if id < 0:
		return -1
	var key: String = String(ctx.data.key_of(&"ports", id))
	return key.get_slice(":", 2).to_int() if key.begins_with("original:port:") else -1


## 79..119 号人物中所在原版港落在指定半区（high：港号 ≥ 42）的原版人物号；港口为空（FF）的不算。
static func task_person_candidates(ctx: FlowContext, high: bool) -> Array[int]:
	var candidates: Array[int] = []
	for raw_id: int in range(
		TaskRules.ORIGINAL_TASK_PERSON_FIRST,
		TaskRules.ORIGINAL_TASK_PERSON_FIRST + TaskRules.ORIGINAL_TASK_PERSON_COUNT
	):
		var person: Person = ctx.state.person(original(ctx, "person", raw_id))
		var raw_port: int = -1 if person == null else original_port(ctx, person.port_id)
		if raw_port >= 0 and (raw_port >= TaskRules.ORIGINAL_LOW_PORT_COUNT) == high:
			candidates.append(raw_id)
	return candidates


## RC-465 DEC-DEFECTS：SNR0 讨债银行入口（114E..1180）按 v23 半区 R(41) 抽欠债人，候选为空时原版无限重抽卡死。
## 候选为空就只写诊断、本次不进事件（不取随机、不改委托、不失败不扣名声），下次进银行再抽；有候选照原版。
static func debt_debtor_missing(ctx: FlowContext, entry: Dictionary) -> bool:
	if str(entry.get("id", "")) != DEBT_ENTRY:
		return false
	var high: bool = TaskRules.number(StoryVars.new(ctx.state.story, "public"), 23) != 0
	if not task_person_candidates(ctx, high).is_empty():
		return false
	Diagnostics.warn(&"story.debt_debtor_no_candidate", {"high": high})
	return true


static func action(ctx: FlowContext, person_id: int, drinking: bool = false) -> FlowResult:
	var result: FlowResult = FlowResult.make()
	result.data = {"handled": false, "keep_menu": true}
	if not matches(ctx, person_id, drinking):
		return result
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	result = (
		await buy_map(ctx)
		if TaskRules.number(bank, 6) == 11
		else await collect_debt(ctx, person_id)
	)
	result.data["handled"] = true
	return result


static func collect_debt(ctx: FlowContext, person_id: int) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var calendar: CalendarService = services.calendar
	var bank: StoryVars = StoryVars.new(owner.story, "public")
	var person: Person = owner.person(person_id)
	var hero: Person = owner.person(owner.player.hero_id)
	if person == null or hero == null or services.fleet == null or services.economy == null:
		Diagnostics.warn(&"story.debt_service_missing")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var result: FlowResult = await TaskUi.message(
		ctx,
		0x260,
		[TaskUi.person(ctx, person_id), TextRef.of(StringName(person.last_name_text_id))]
	)
	if result.kind != FlowResult.Kind.OK:
		return result
	var escape: bool = ctx.rng.main.roll(100, &"story.debt.escape_check") > hero.luck
	if escape:
		escape = ctx.rng.main.roll(3, &"story.debt.escape") == 0
	if escape:
		for code: int in [0x262, 0x265]:
			result = await TaskUi.message(ctx, code)
			if result.kind != FlowResult.Kind.OK:
				return result
		var old_port: int = original_port(ctx, person.port_id)
		if old_port < 0:
			Diagnostics.warn(&"story.debt_port_domain_missing")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var target: int = ctx.rng.main.roll(
			(
				TaskRules.ORIGINAL_LOW_PORT_COUNT
				if old_port < TaskRules.ORIGINAL_LOW_PORT_COUNT
				else TaskRules.ORIGINAL_HIGH_PORT_COUNT
			),
			&"story.debt.port"
		)
		if old_port >= TaskRules.ORIGINAL_LOW_PORT_COUNT:
			target += TaskRules.ORIGINAL_LOW_PORT_COUNT
		var port: int = original(ctx, "port", target)
		if port < 0 or not services.fleet.commit_world_person(person_id, {"port_id": port}):
			Diagnostics.warn(&"story.debt_port_unavailable")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		result.data["keep_menu"] = false
		return result
	result = await TaskUi.message(ctx, 0x261, [IntOps.u16(5 * TaskRules.number(bank, 19))])
	if result.kind != FlowResult.Kind.OK:
		return result
	result = await TaskUi.message(ctx, 0x266)
	if result.kind != FlowResult.Kind.OK:
		return result
	services.economy.add_money(
		TaskRules.debt_amount(TaskRules.number(bank, 19)), &"story.debt_principal"
	)
	if (
		ctx.state != owner
		or ctx.services != services
		or owner.calendar != clock
		or services.calendar != calendar
	):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	bank.write("v18", 0)  # CH2B524/528现金先提交，2B52C后清WORD。
	result.data["keep_menu"] = true
	return result


static func buy_map(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var calendar: CalendarService = services.calendar
	var bank: StoryVars = StoryVars.new(owner.story, "public")
	var target: int = IntOps.u8(TaskRules.number(bank, 18))
	var map_id: int = original(ctx, "item", IntOps.u8(target - 10))
	var item_id: int = original(ctx, "item", target)
	var world: WorldService = services.world as WorldService
	if services.economy == null or world == null or map_id < 0:
		Diagnostics.warn(&"story.map_service_missing")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if owner.party.item_ids.has(map_id):
		return await TaskUi.message(ctx, 0x36f)
	var result: FlowResult = await TaskUi.message(ctx, 0x25c, [TaskUi.item(ctx, item_id)])
	if result.kind != FlowResult.Kind.OK:
		return result
	var answer: Choice = await ctx.ui.confirm(TaskUi.text(0x25d))
	if (
		ctx.state != owner
		or ctx.services != services
		or owner.calendar != clock
		or services.calendar != calendar
	):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if answer.cancelled or answer.value == 0:
		return FlowResult.make()
	if IntOps.s32(services.economy.get_money()) < 1000:
		return await TaskUi.message(ctx, 0x25f)
	result = await TaskUi.message(ctx, 0x25e)
	if result.kind != FlowResult.Kind.OK:
		return result
	# 成交文案在满袋判定之前，只有成功占首空槽才标发现并扣款。
	if not services.economy.add_battle_item(map_id):
		return await TaskUi.message(ctx, 0x370)
	var item: ItemState = null
	for candidate: ItemState in owner.items:
		if candidate.id == map_id:
			item = candidate
	if item == null:
		Diagnostics.warn(&"story.map_instance_missing")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	world.mark_discovered(item.rating_or_discovery)
	if (
		ctx.state != owner
		or ctx.services != services
		or owner.calendar != clock
		or services.calendar != calendar
	):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	services.economy.add_money(-1000, &"story.task_map")
	return FlowResult.make()


static func guild_help(ctx: FlowContext, port: int) -> FlowResult:
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var mode: int = TaskRules.number(bank, 6)
	if IntOps.s16(mode) < 6:
		var home: int = original(ctx, "port", IntOps.u8(TaskRules.number(bank, 16)))
		return await TaskUi.message(
			ctx, 0x3a3 if home == port else 0x152, [] if home == port else [TaskUi.port(ctx, home)]
		)
	var target: int = IntOps.u8(TaskRules.number(bank, 18))
	if (
		mode != 11
		or ctx.state.party.item_ids.has(original(ctx, "item", target))
		or ctx.state.party.item_ids.has(original(ctx, "item", IntOps.u8(target - 10)))
	):
		return await TaskUi.message(ctx, 0x253)
	if TaskRules.number(bank, 16) == 255:
		bank.write(
			"v16", ctx.rng.main.roll(TaskRules.ORIGINAL_LOW_PORT_COUNT, &"story.task.clue_port")
		)
	var home: int = original(ctx, "port", IntOps.u8(TaskRules.number(bank, 16)))
	var item: TextRef = TaskUi.item(ctx, original(ctx, "item", target))
	if home != port:
		var owner: GameState = ctx.state
		var services: Services = ctx.services
		var clock: Calendar = owner.calendar
		var calendar: CalendarService = services.calendar
		for code: int in [0x256, 0x258, 0x259]:
			var args: Array = (
				[item, TaskUi.port(ctx, home)]
				if code == 0x256
				else ([TaskUi.port(ctx, home)] if code == 0x258 else [])
			)
			# 中文2fd9:d03f..d051：0x258 后同框追加目标港经纬度（2A5B4），再接 0x259。
			var suffix: TextRef = ItemUseFlow.port_reading(ctx, home) if code == 0x258 else null
			var result: FlowResult = await TaskUi.message(ctx, code, args, suffix)
			if result.kind != FlowResult.Kind.OK:
				return result
			if code == 0x258:
				ctx.events.emit(&"story.task_location", {"port_id": home})
				if (
					ctx.state != owner
					or ctx.services != services
					or owner.calendar != clock
					or services.calendar != calendar
				):
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		return FlowResult.make()
	if TaskRules.number(bank, 17) == 255:
		var high: bool = (
			ctx.rng.main.roll(IntOps.u16(TaskRules.number(bank, 23) + 1), &"story.task.clue_half")
			!= 0
		)
		var candidates: Array[int] = task_person_candidates(ctx, high)
		if candidates.is_empty():
			# 原版候选为空时无限重抽卡死；DEC-DEFECTS（RC-325）：只诊断并取消，v17 留 FF 下次重抽。
			Diagnostics.warn(&"story.task_clue_no_candidate")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		while true:
			var raw_id: int = (
				TaskRules.ORIGINAL_TASK_PERSON_FIRST
				+ ctx.rng.main.roll(TaskRules.ORIGINAL_TASK_PERSON_COUNT, &"story.task.clue_person")
			)
			bank.write("v17", raw_id)
			if candidates.has(raw_id):
				break
	var person_id: int = original(ctx, "person", IntOps.u8(TaskRules.number(bank, 17)))
	var person: Person = ctx.state.person(person_id)
	if person == null:
		Diagnostics.warn(&"story.task_clue_person_missing")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var result: FlowResult = await TaskUi.message(
		ctx,
		0x254,
		[item, TaskUi.person(ctx, person_id), TextRef.of(StringName(person.last_name_text_id))]
	)
	return await TaskUi.message(ctx, 0x255) if result.kind == FlowResult.Kind.OK else result
