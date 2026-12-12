# MOD08 cartographer-contract/report：菜单25的Report选择立即锁定本次访问。
class_name CartographerFlow
extends RefCounted


static func run(ctx: FlowContext, world: WorldService, resident: Notable) -> FlowResult:
	var dialog: WorldDialog = WorldDialog.new(ctx, world)
	var has_map: bool = TreasureMapFlow.first_map(ctx) != null
	var reported: bool = false
	while dialog.valid():
		var active: bool = resident.contract_condition_4
		var choice: Choice = await dialog.choose(
			&"world.cartographer",
			[
				MenuOption.make(0, TextRef.ui("world.contract"), not active),
				MenuOption.make(
					1,
					TextRef.ui("world.learn"),
					not ctx.state.person(ctx.state.player.hero_id).skills.has("cartography")
				),
				MenuOption.make(2, TextRef.ui("world.chart_report"), active and not reported),
				MenuOption.make(3, TextRef.ui("world.locate"), has_map)
			]
		)
		if choice.cancelled:
			break
		# 契约 29（portrait-callsites.md 32F7C）：选项之后 7EAC 画制图学者，处理完该项 32F9E 关窗。
		ctx.ui.show_portrait(DialogPortrait.Kind.RESIDENT, resident.id)
		var handled: FlowResult = await _act(
			ctx, world, dialog, resident, choice.value, has_map, reported
		)
		DialogPortrait.close(ctx)
		if choice.value == 2 and active:
			reported = true
		if handled.kind != FlowResult.Kind.OK:
			return handled
	return dialog.result()


static func _act(
	ctx: FlowContext,
	world: WorldService,
	dialog: WorldDialog,
	resident: Notable,
	value: int,
	has_map: bool,
	reported: bool
) -> FlowResult:
	var active: bool = resident.contract_condition_4
	match value:
		0:
			if not active:
				await contract(dialog, resident)
		1:
			await SkillTeachingFlow.cartography(dialog)
		2:
			if active and not reported:
				await report(dialog, resident)
		3:
			if has_map:
				return await TreasureMapFlow.run(ctx, world)
	return FlowResult.make()


static func contract(dialog: WorldDialog, resident: Notable) -> void:
	# 中文32AB7..32AF7：495→技能门（496）→497接是否框；选否显示499。
	if not await dialog.show(495):
		return
	if not dialog.ctx.state.person(dialog.ctx.state.player.hero_id).skills.has("cartography"):
		await dialog.show(496)
		return
	if not await dialog.confirm(497):
		if dialog.valid():
			await dialog.show(499)
		return
	for other: Notable in dialog.ctx.state.notables:
		if other.category == 1:
			other.contract_condition_4 = false
	resident.contract_condition_4 = true
	dialog.ctx.state.world.unreported_charted = 0
	await dialog.show(500)


static func report(dialog: WorldDialog, resident: Notable) -> void:
	var ctx: FlowContext = dialog.ctx
	var world: WorldState = ctx.state.world
	var pending: int = world.unreported_charted
	if pending == 0:
		await dialog.show(506)
		return
	if ctx.services.economy == null:
		dialog.world.warn_once(&"world.report_economy_unwired")
		return
	var completed: bool = world.total_charted >= 3300
	if completed:
		ChartRules.finish(world)
		if not await dialog.show(507):
			return
	var reward: int = 20 * (5 - CollectorFlow.coefficient(resident)) * pending
	if not await dialog.show(508, [reward]):
		return
	if not completed and not await dialog.show(509):
		return
	dialog.world.add_fame(&"adventure", IntOps.u16(5 * pending), &"world.chart_report")
	var paid: int = mini(IntOps.s32(600000000 - ctx.services.economy.get_money()), reward)
	ctx.services.economy.add_money(paid, &"world.chart_report")
	# 通知卡片（11-03）：测绘报告拿到的报酬。
	ctx.events.emit(
		&"world.report_rewarded",
		{"kind": &"chart", "site_id": -1, "money": paid, "fame": IntOps.u16(5 * pending)}
	)
	world.unreported_charted = 0
