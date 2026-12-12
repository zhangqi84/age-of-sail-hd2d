# MOD08探索collector-contract/report/rumor；中文版32726..328B0奖励，逐条提交。
class_name CollectorFlow
extends RefCounted


static func run(ctx: FlowContext, world: WorldService, resident: Notable) -> FlowResult:
	var dialog: WorldDialog = WorldDialog.new(ctx, world)
	# 中文32A18：已签约显示478（主角姓氏），否则477。
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	var greeting: bool = (
		await dialog.show(478, [WorldText.last_name(hero)])
		if resident.contract_condition_4
		else await dialog.show(477)
	)
	if not greeting:
		return dialog.result()
	while dialog.valid():
		var active: bool = resident.contract_condition_4
		var selected: Choice = await dialog.choose(
			&"world.collector",
			[
				MenuOption.make(0, TextRef.ui("world.contract"), not active),
				MenuOption.make(1, TextRef.ui("world.report"), active),
				MenuOption.make(2, TextRef.ui("world.rumor"), active)
			]
		)
		if selected.cancelled:
			break
		# 契约 29（portrait-callsites.md 32A81）：选项之后 7EAC 画收藏家，处理完该项 32AA3 关窗。
		ctx.ui.show_portrait(DialogPortrait.Kind.RESIDENT, resident.id)
		match selected.value:
			0:
				if not active:
					await contract(dialog, resident)
			1:
				if active:
					await report(dialog, resident)
			2:
				if active:
					await rumor(dialog)
		DialogPortrait.close(ctx)
	return dialog.result()


static func contract(dialog: WorldDialog, resident: Notable) -> void:
	# 中文326BA..326E0：先480（主角姓氏）等键，再481是否框。
	var hero: Person = dialog.ctx.state.person(dialog.ctx.state.player.hero_id)
	if not await dialog.show(480, [WorldText.last_name(hero)]):
		return
	if not await dialog.confirm(481):
		if dialog.valid():
			await dialog.show(482)
		return
	for other: Notable in dialog.ctx.state.notables:
		if other.category == 0:
			other.contract_condition_4 = false
	resident.contract_condition_4 = true
	await dialog.show(483)


static func coefficient(resident: Notable) -> int:
	return (1 if resident.contract_condition_0 else 0) + (2 if resident.contract_condition_1 else 0)


static func report(dialog: WorldDialog, resident: Notable) -> void:
	var ctx: FlowContext = dialog.ctx
	var options: Array[MenuOption] = []
	for identifier: int in ctx.data.ids(&"discoveries"):
		var site: DiscoveryState = dialog.world.discovery(identifier)
		if site != null and not site.excluded and site.discovered and not site.reported:
			options.append(MenuOption.make(identifier, WorldText.discovery(ctx, identifier)))
	if options.is_empty():
		await dialog.show(484)
		return
	if not await dialog.show(485):
		return
	var choice: Choice = await dialog.choose(&"world.discovery.report", options)
	if (
		choice.cancelled
		or not options.any(func(option: MenuOption) -> bool: return option.value == choice.value)
	):
		return
	var definition: DiscoveryDef = ctx.data.discovery(choice.value)
	var reward: Vector2i = ExploreRules.report_reward(definition.difficulty, coefficient(resident))
	if ctx.services.economy == null:
		dialog.world.warn_once(&"world.report_economy_unwired")
		return
	if not await dialog.show(
		486 + IntOps.div_trunc(definition.difficulty, 25),
		[WorldText.discovery(ctx, choice.value), reward.x]
	):
		return
	# 中文32845..32863：先ADD/ADC形成u32总额，再按s32比较600M；
	# 不等价于制图32D39..32D59的min(s32(cap-cash),reward)。
	var cash: int = ctx.services.economy.get_money()
	var total: int = IntOps.u32(cash + reward.x)
	if IntOps.s32(total) > 600000000:
		total = 600000000
	ctx.services.economy.add_money(total - cash, &"world.discovery_report")
	dialog.world.add_fame(&"adventure", reward.y, &"world.discovery_report")
	dialog.world.discovery(choice.value).reported = true
	# 通知卡片（11-03）：报告发现拿到的报酬（实际入账金额与冒险名声）。
	(
		ctx
		. events
		. emit(
			&"world.report_rewarded",
			{
				"kind": &"discovery",
				"site_id": choice.value,
				"money": total - cash,
				"fame": reward.y,
			}
		)
	)


static func rumor(dialog: WorldDialog) -> void:
	var ctx: FlowContext = dialog.ctx
	var target: DiscoveryDef
	for identifier: int in ctx.data.pool(&"discoveries", &"original"):
		var key: String = ctx.data.key_of(&"discoveries", identifier)
		if key.get_slice(":", 2).to_int() >= 50:
			continue
		var site: DiscoveryState = dialog.world.discovery(identifier)
		if site != null and not site.excluded and not site.rumor:
			target = ctx.data.discovery(identifier)
			break
	if target == null:
		await dialog.show(491)
		return
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	var coordinates: Dictionary
	if ctx.rng.main.roll(80, &"world.rumor.truth") <= hero.luck:
		coordinates = ExploreRules.exact_coordinates(Vector2i(target.world_x, target.world_y))
	else:
		var lon: int = ctx.rng.main.roll(72, &"world.rumor.longitude")
		var lat: int = ctx.rng.main.roll(27, &"world.rumor.latitude")
		# 原版b<27而测试b>=50：错误半球仍保留，不按现代地图常识修正。
		coordinates = {
			"longitude": absi(lon - 36) * 5,
			"latitude": absi(lat - 10) * 5,
			"west": lon >= 36,
			"north": lat >= 50
		}
	# 中文328B0：有目标直接显示492，没有英文版的前置句。
	await dialog.show(492, WorldText.rumor_args(coordinates))
