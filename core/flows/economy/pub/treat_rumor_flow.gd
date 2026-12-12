# R6:DOS-CH:PUB-TREAT：七国门→港口/货物fallback；不揭图、不推进任务。
class_name PubTreatRumorFlow
extends RefCounted

const NATION_COUNT: int = 7  # 中文2B074七国扫描。
const PORT_COUNT: int = 100  # 中文2AC99原版普通港坐标索引域。
const REGION_COUNT: int = 8  # 中文2AD17八个128字节价格区。


## 中文2B0FD：bound按16位形成；比较当前港Economy，而非rank/fame/气氛。
static func fallback_bound(strength: int) -> int:
	return IntOps.u16(1300 - IntOps.u16(12 * strength))


static func run(ctx: FlowContext, port_id: int, strength: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	if ctx.rng.main.roll(200, &"pub.treat.nation_check") < d.services.economy.hero().luck:
		for identifier: int in NATION_COUNT:
			var draw: int = ctx.rng.main.roll(3, &"pub.treat.nation")
			var nation: NationState
			for candidate: NationState in ctx.state.nations:
				if candidate.id == identifier:
					nation = candidate
					break
			if draw != 0 and nation != null and nation.strategy_mode in [3, 7]:
				if not await show(d, 37):
					return d.result()
				await show(
					d,
					40,
					[
						TextRef.of(
							StringName(
								"dos-zh:MAIN.EXE:byte:%08X" % CombatText.NATION_OFFSETS[identifier]
							)
						)
					]
				)
				return d.result()
	if (
		ctx.rng.main.roll(fallback_bound(strength), &"pub.treat.fallback")
		> ctx.state.port(port_id).commerce
	):
		await port_rumor(d, port_id)
	else:
		await goods_rumor(d, port_id)
	return d.result()


static func show(d: FacilityDialog, code: int, args: Array = [], suffix: TextRef = null) -> bool:
	var shown: TextRef = PubText.message(code, args)
	if suffix != null:
		shown = ItemUseRules.concat(shown, suffix)
	await d.ctx.ui.show_text(shown)
	return d.valid()


## 中文2AC99：每轮严格R5后R2；十轮全失败静默。
static func port_rumor(d: FacilityDialog, port_id: int) -> void:
	var current: int = TaskNativeFlow.original_port(d.ctx, port_id)
	if current < 0:
		Diagnostics.warn(&"pub.treat_port_domain_missing", {"port": port_id})
		return
	for attempt: int in 10:
		var distance: int = d.ctx.rng.main.roll(5, &"pub.treat.port_distance")
		var direction: int = d.ctx.rng.main.roll(2, &"pub.treat.port_direction")
		var ordinal: int = current + distance if direction != 0 else current - distance
		if ordinal < 0 or ordinal >= PORT_COUNT:
			continue
		var identifier: int = TaskNativeFlow.original(d.ctx, "port", ordinal)
		var location: PortLocation = NationDomain.location(d.state, identifier)
		if location == null or location.known:
			continue  # +15 bit10是known，不是lookout_excluded(bit20)。
		# 中文2AC36..2AC58：37 后同框追加该港经纬度（2A5B4，只读），再接 130 港名；三段同一页，只等一次键。
		# RC-436：130 原文以“的”开头接在经纬度后，拆成两页会单独显示“的…港你去过吗？”。
		var question: TextRef = ItemUseRules.concat(
			ItemUseFlow.port_reading(d.ctx, identifier),
			PubText.message(130, [TaskUi.port(d.ctx, identifier)])
		)
		if not await show(d, 37, [], question):
			return
		var port: PortState = d.state.port(identifier)
		var good: GoodsDef = null if port == null else d.ctx.data.goods(port.specialty_goods_id)
		if good == null:
			await show(d, 742)
		else:
			await show(d, 131, [good.name])
		return


## 中文2ADA4：最多50次，先R10库存记录后R5货位；全空回港口辅助。
static func goods_rumor(d: FacilityDialog, port_id: int) -> void:
	for attempt: int in 50:
		var record: int = d.ctx.rng.main.roll(10, &"pub.treat.goods_record")
		var slot: int = d.ctx.rng.main.roll(5, &"pub.treat.goods_slot")
		var goods_id: int = -1
		for inventory: ShipInventory in d.state.inventories:
			if inventory.slot == record and slot < inventory.cargo_goods_ids.size():
				goods_id = inventory.cargo_goods_ids[slot]
				break
		if goods_id >= 0 and d.ctx.data.goods(goods_id) != null:
			await goods_report(d, goods_id)
			return
	await port_rumor(d, port_id)


## 中文2AD17：严格高于当前已采纳最佳才R8，零抽签不更新。
static func goods_report(d: FacilityDialog, goods_id: int) -> void:
	var best: int = 0
	var selected: int = 0
	for ordinal: int in REGION_COUNT:
		for row: Dictionary in d.ctx.data.table(&"trade_regions"):
			if row["id"] != ordinal:
				continue
			var region: TradeRegionDef = TradeRegionDef.new(row)
			var price: int = IntOps.s16(region.sell_price(goods_id))
			if price > best and d.ctx.rng.main.roll(8, &"pub.treat.goods_region") != 0:
				best = price
				selected = ordinal
	if not await show(d, 846, [d.ctx.data.goods(goods_id).name]):
		return
	if not await show(d, 385 + selected):
		return
	await show(d, 847)
