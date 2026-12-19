# WD4 / MOD08 wind-update：风流→载荷→公告/损伤/结束→本轮新准入。
# 每次提示后的上下文检查截断旧调用栈；损伤逐船提交，不整体回滚。
class_name WorldWeatherFlow
extends RefCounted

## 有“粗鲁/另一口吻”成对句的公告首号（暴风雨、无风、浓雾开始，失踪，失事，闯过难关，起风）。
const ALTERNATE_BASES: Array[int] = [336, 352, 354, 356, 358, 360, 362]


static func run(ctx: FlowContext, world: WorldService) -> FlowResult:
	world.weather_day(ctx.rng.main)
	if world.weather_sample.x < 0:
		return FlowResult.make()  # 旧内容包/无玩家实体：拒绝猜测风表，查询已给诊断。
	if ctx.services.fleet == null:
		world.warn_once(&"world.weather_fleet_unwired")
		return FlowResult.make()
	ctx.services.fleet.refresh_weather_loads()
	var control: VoyageControl = world.state.voyage
	if world.state.world.current_port_id != -1:
		control.anomaly = 0
		return FlowResult.make()
	if control.anomaly != 0:
		var active: FlowResult = await apply_active(ctx, world)
		if active.kind != FlowResult.Kind.OK:
			return active
	if control.anomaly == 0:
		return await admit(ctx, world)
	return FlowResult.make()


static func apply_active(ctx: FlowContext, world: WorldService) -> FlowResult:
	var control: VoyageControl = world.state.voyage
	if control.announcement_pending:
		var announced: FlowResult = await say(
			ctx, world, "world.weather_begin", 350 + 2 * control.anomaly
		)
		if announced.kind != FlowResult.Kind.OK:
			return announced
		control.announcement_pending = false
		control.announced = true
	if control.anomaly == 1 and control.landing_kind == 0:
		var damaged: FlowResult = await storm(ctx, world)
		# 中文1EDD1/1F033的清音属于失事/终止结算，并非每次逐船损伤。
		# 合同§2.1：持续暴风雨声直到明确停止；每日OK且天气仍1时保持播放。
		# 读档中断时新会话负责清除，旧调用栈不得停止新档续播。
		if (
			damaged.kind != FlowResult.Kind.LOAD_REQUESTED
			and (damaged.kind != FlowResult.Kind.OK or control.anomaly != 1)
		):
			AudioCues.sfx_clear(ctx)
		if damaged.kind != FlowResult.Kind.OK:
			return damaged
	var message: int = WeatherRules.expire(control, world.weather_sample.x, ctx.rng.main)
	if message != 0:
		# 中文2E980/2E9B4：暴风雨停止公告前清除。
		if message == 360:
			AudioCues.sfx_clear(ctx)
		var ended: FlowResult = await say(ctx, world, "world.weather_end", message)
		if ended.kind != FlowResult.Kind.OK:
			return ended
	ctx.events.emit(&"world.weather_changed", {"anomaly": control.anomaly})
	return FlowResult.make()


static func storm(ctx: FlowContext, world: WorldService) -> FlowResult:
	for desc: FleetShip in SupplyRules.active(world.state):
		var inventory: ShipInventory = ShipRules.inventory(world.state, desc.ship_uid)
		if inventory == null:
			world.warn_once(&"world.storm_ship_reference_missing")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var captain: Person = world.state.person(inventory.captain_id)
		var ship: Ship = world.state.ship(desc.ship_uid)
		if captain == null or ship == null:
			world.warn_once(&"world.storm_ship_reference_missing")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var model: ShipTypeDef = world.data.ship_type(ship.type_id)
		if model == null:
			world.warn_once(&"world.storm_ship_type_missing")
			return FlowResult.make()
		var damage: int = WeatherRules.storm_damage(
			captain.seamanship, captain.nav_level, ship.navigation_condition_64, ctx.rng.main
		)
		var values: Dictionary = WeatherRules.damaged_condition(
			desc.durability,
			desc.max_durability,
			desc.rudder,
			desc.sails,
			model.base_durability,
			damage
		)
		if not ctx.services.fleet.apply_ship_condition(desc.ship_uid, values):
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if desc.durability > 0:
			continue
		if captain.id == world.state.player.hero_id:
			# 中文1EEE3/1EEE8直接跳1EFFF→1F004写18；没有前置1031。
			var ended: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, 0x18)
			ended.data["defeat_reason"] = &"storm_sunk"
			return ended
		# 肖像高BYTE C0为generic；不能以人物ID区间判断扩展人物。
		# 具名路径先移出名册→提示失船/获救→恢复名册→release。
		# 原合同先release后补回；正常最终岗位/实体相同，await处保留已提交前缀。
		var named: bool = ((captain.portrait_selector >> 8) & 0xc0) == 0
		var ship_name: Variant = WorldText.ship(world.state, desc.ship_uid)
		var roster_slot: int = ctx.state.party.person_ids.find(captain.id)
		if named:
			if roster_slot >= 0:
				ctx.services.fleet.set_weather_roster(roster_slot, -1)
		elif not ctx.services.fleet.release_weather_ship(desc.ship_uid, false):
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var lost: FlowResult = await say(ctx, world, "world.storm_lost", 358, [ship_name])
		if lost.kind != FlowResult.Kind.OK:
			return lost
		if named:
			lost = await say(
				ctx, world, "world.storm_rescued", 809, [InformationText.person_first(captain)]
			)
			if lost.kind != FlowResult.Kind.OK:
				return lost
			if roster_slot >= 0:
				ctx.services.fleet.set_weather_roster(roster_slot, captain.id)
			if not ctx.services.fleet.release_weather_ship(desc.ship_uid, true):
				return FlowResult.make(FlowResult.Kind.CANCELLED)
	refresh_strength(ctx)
	return FlowResult.make()


## EN1D40F，活动船当前耐久合计；零值同时清fleet active，不能以船数代替。
static func refresh_strength(ctx: FlowContext) -> void:
	var total: int = 0
	for desc: FleetShip in SupplyRules.active(ctx.state):
		total = IntOps.u16(total + desc.durability)
	ctx.services.fleet.set_weather_strength(
		IntOps.u8(IntOps.div_trunc(IntOps.s16(total + 4), 5)), total == 0
	)


static func admit(ctx: FlowContext, world: WorldService) -> FlowResult:
	var ships: Array[FleetShip] = SupplyRules.active(world.state)
	var figure_sum: int = 0
	for desc: FleetShip in ships:
		figure_sum += ShipRules.inventory(world.state, desc.ship_uid).figurehead
	if not WeatherRules.admission_gate(
		world.weather_sample.x,
		WeatherRules.weather_luck(world.state),
		figure_sum,
		ships.size(),
		ctx.rng.main
	):
		return FlowResult.make()
	if (world.weather_sample.x & 0x40) != 0:
		var lost: FlowResult = await missing_ship(ctx, world, ships)
		if lost.kind != FlowResult.Kind.OK:
			return lost
	var control: VoyageControl = world.state.voyage
	var kind: int = WeatherRules.admit_kind(
		world.weather_sample.y, control.wind_speed, control.balm_days, ctx.rng.main
	)
	if kind == 0:
		return FlowResult.make()
	control.anomaly = kind
	# 中文1EC19/1EC44：暴风雨状态成立时立即发音，不等下次公告。
	if kind == 1:
		AudioCues.sfx(ctx, 4)
	control.announcement_pending = true
	var officer: Person = WeatherRules.warning_officer(world.state)
	if officer != null and ctx.rng.main.roll(100, &"world.weather.warning") <= officer.intuition:
		var message: int = 336 + 4 * kind + (2 if officer.knowledge < 70 else 0)
		message += 1 if officer.alternate_speech else 0
		return await say(ctx, world, "world.weather_warning", message, [officer.id])
	return FlowResult.make()


static func missing_ship(
	ctx: FlowContext, world: WorldService, ships: Array[FleetShip]
) -> FlowResult:
	for desc: FleetShip in ships:
		var inventory: ShipInventory = ShipRules.inventory(world.state, desc.ship_uid)
		if inventory.captain_id == world.state.player.hero_id:
			continue
		var captain: Person = world.state.person(inventory.captain_id)
		if captain == null:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var roll: int = ctx.rng.main.roll(100, &"world.weather.missing_ship")
		if roll > captain.luck and ((captain.portrait_selector >> 8) & 0xc0) != 0:
			# 中文1EAFF→1E9F7：336（发言人+2F位8为337），参数为该船名（5C7A按槽取）。
			# 船名在移出前取好，移出后船记录可能已不存在。
			var name: Variant = WorldText.ship(world.state, desc.ship_uid)
			if not ctx.services.fleet.release_weather_ship(desc.ship_uid, false):
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			return await say(ctx, world, "world.ship_missing", 336, [name])
	return FlowResult.make()


## 中文1EA0B/1EF33/1EFAB/1F042/1F0BC/1F17A：909B 说话者存在且人物 +2F bit08 置位时改说成对的
## 下一句（336、350+2k、358、360、362 各自 +1）；雾散 1F120 固定 364，获救 809 无成对句。
static func advisor_message(state: GameState, speaker: int, message: int) -> int:
	var person: Person = state.person(speaker) if speaker != -1 else null
	if person != null and person.alternate_speech and message in ALTERNATE_BASES:
		return message + 1
	return message


static func say(
	ctx: FlowContext, world: WorldService, key: String, message: int, args: Array = []
) -> FlowResult:
	var services: Services = ctx.services
	var clock: Calendar = ctx.state.calendar
	var calendar: CalendarService = ctx.services.calendar
	# 契约 29（portrait-callsites.md）：预兆（1EBDF）由过了直觉门的那人说（7F06）；其余公告——暴风雨来临
	# 1F17A、闯过难关与起风 1F0BC、雾散 1F120、失事与获救 1EF33/1EFAB/1F042、失踪 1EA0B——由参谋（副官优先）说。
	# 都在印完后关窗。
	var spoken: int = message
	if key == "world.weather_warning":
		var officer: int = args[0]
		DialogPortrait.show_person(ctx, officer)
	else:
		spoken = advisor_message(ctx.state, DialogPortrait.show_advisor(ctx), message)
	await ctx.ui.show_text(TextRef.ui(key, [spoken] + args))
	DialogPortrait.close(ctx)
	if not world.owns(ctx, services, clock, calendar):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make()
