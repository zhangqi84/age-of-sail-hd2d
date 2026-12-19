# PORT-DEPART-GATE/COMMIT：先人员食水门→确认→出港；取消无写入，无额外INC。
# OK.value=1表示已交给航行父层，data保留实际地点；父层不能只凭value认定海上。
class_name HarborSailFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var dialog: HarborDialog = HarborDialog.new(ctx)
	var gate: Dictionary = HarborRules.departure(ctx.state)
	var message: int = gate.message
	var spent: int = -1
	# A3 码-03（定稿帧 14）：HD 皮肤把出航门画成检查卡；卡上点“调配给”先开配给面板，回来重问一次。
	# 配给比例不改出航门（天数按食水合计算），重问只为让玩家调完再决定；经典皮肤不会答出文字钮。
	while true:
		dialog.linked = false
		dialog.quick_supply = false
		var card: ConfirmCardSpec = sail_card(ctx, gate)
		if spent >= 0:
			card.footnote = TextRef.ui("harbor.quick.done", [spent])
		if not gate.allowed:
			if message != 0:
				await dialog.show(message, [], refusal_reason(gate), card)
		elif await dialog.confirm(message, [gate.days], card):
			break
		if not dialog.valid():
			return dialog.result()
		if dialog.quick_supply:
			var economy: EconomyService = ctx.services.economy
			var before: int = economy.get_money()
			if await HarborSupplyFlow.quick(ctx, dialog):
				spent = before - economy.get_money()
				ctx.events.emit(&"economy.supplied", {"money": spent, "on_checklist": true})
		elif dialog.linked:
			await RationFlow.run(ctx)
		else:
			return dialog.result()
		if not dialog.valid():
			return dialog.result()
		gate = HarborRules.departure(ctx.state)
		message = gate.message
	if ctx.services.voyage == null or ctx.services.fleet == null:
		ctx.services.economy.warn_unwired(&"harbor.departure_unwired")
		return dialog.result()
	ctx.events.emit(&"voyage.departure_log", {"port_id": port_id})
	# #321 中文2CC0C..2CC1B：确认出航后写日志type1（物资天数、港口）。
	if ctx.services.world is WorldService:
		var days: int = gate.days
		(ctx.services.world as WorldService).append_voyage_log(
			VoyageLogRules.KIND_DEPARTURE, days, port_id
		)
	await ctx.services.voyage.depart(ctx, port_id)
	var result: FlowResult = dialog.result()
	if result.kind == FlowResult.Kind.OK:
		result.value = 1
		result.data["resume_voyage"] = true
	return result


## A3 出航检查卡（只读）：出航门的结果（message 57–61 句号、allowed、days），缺水手的船（按舰队顺序），
## 以及全舰队的食水与船员合计（HarborRules.totals，缺水手时也照算，规则不变）。原版食水按全舰队算，
## 卡上写不出“哪条船缺粮水”，只有缺水手能落到具体某条船。
static func checklist(ctx: FlowContext) -> Dictionary:
	var gate: Dictionary = HarborRules.departure(ctx.state)
	var total: Dictionary = HarborRules.totals(ctx.state)
	var crewless: Array[int] = []
	if gate.has("ship_uids"):
		var listed: Array = gate["ship_uids"]
		crewless.assign(listed)
	return {
		"message": gate["message"],
		"allowed": gate["allowed"],
		"days": total["days"],
		"food": total["food"],
		"water": total["water"],
		"crew": total["crew"],
		"crewless_uids": crewless
	}


## A3 码-03 出航检查卡（定稿帧 14）：水手、淡水、食物三行各带勾叉，保留原版出航门，展示按配给扣除离港消耗的续航。
## 食水按全舰队合计算天数（主导 11-12：不写哪条船缺）；只有缺水手落到具体船。全舰队没有一个水手时
## 食水不计天数，两行不画。不能出航时“是”禁用。卡下“调配给 ›”开配给面板（A2 城 12）。
static func sail_card(ctx: FlowContext, gate: Dictionary) -> ConfirmCardSpec:
	var check: Dictionary = checklist(ctx)
	var rows: Array[Dictionary] = []
	var crewless: Array[int] = check["crewless_uids"]
	if crewless.is_empty():
		rows.append(ConfirmCardSpec.check(ConfirmCardSpec.MARK_OK, TextRef.ui("harbor.check.crew")))
	else:
		rows.append(
			ConfirmCardSpec.check(
				ConfirmCardSpec.MARK_FAIL,
				TextRef.ui("harbor.check.no_crew", [_ship_names(crewless)])
			)
		)
	var crew: int = check["crew"]
	var plan: FleetSupplyPlan = FleetSupplyPlan.capture(ctx.state, 0)
	var water_days: int = FleetSupplyPlan.endurance(plan.water, plan.daily_water)
	var food_days: int = FleetSupplyPlan.endurance(plan.food, plan.daily_food)
	if crew > 0:
		for kind: StringName in [&"water", &"food"]:
			var stock: int = check[String(kind)]
			var days: int = water_days if kind == &"water" else food_days
			var item: TextRef = TextRef.ui("supply." + String(kind))
			if stock >= crew:
				rows.append(
					ConfirmCardSpec.check(
						ConfirmCardSpec.MARK_OK, TextRef.ui("harbor.check.days", [item, days])
					)
				)
			else:
				rows.append(
					ConfirmCardSpec.check(
						ConfirmCardSpec.MARK_FAIL, TextRef.ui("harbor.check.short", [item])
					)
				)
	var code: int = gate["message"]
	var allowed: bool = gate["allowed"]
	var days_total: int = mini(water_days, food_days)
	var ask: TextRef = (
		TextRef.ui("harbor.quick.depart", [days_total])
		if allowed
		else TextRef.ui("harbor.message", [code])
	)
	var card: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("harbor.check.title"), rows, ask, not allowed
	)
	card.link = TextRef.ui("harbor.check.ration")
	card.action = TextRef.ui("harbor.quick.open")
	return card


## 按舰队顺序用顿号连起船名（同 RC-035 出航被拒的说明）。
static func _ship_names(uids: Array[int]) -> TextRef:
	var names: TextRef = TextRef.ui("ship.name", [uids[0]])
	for index: int in range(1, uids.size()):
		names = TextRef.ui("harbor.ship_list", [names, TextRef.ui("ship.name", [uids[index]])])
	return names


## DEC-DEPART-REASON：出航被拒的具体原因（产品差异）；原台词与判定照原版。
static func refusal_reason(gate: Dictionary) -> TextRef:
	var message: int = gate.message
	if message == 0x39 and gate.has("ship_uid"):
		var listed: Array = gate.get("ship_uids", [gate.ship_uid])
		var uids: Array[int] = []
		uids.assign(listed)
		# RC-035：多艘缺水手时按舰队顺序用顿号列出（“甲号、乙号没有水手。”）。
		return TextRef.ui("harbor.depart_no_crew", [_ship_names(uids)])
	if message == 0x3b:
		var crew: int = gate.get("crew", 0)
		var food: int = gate.get("food", 0)
		var water: int = gate.get("water", 0)
		var short_food: bool = food < crew
		var short_water: bool = water < crew
		if short_food and not short_water:
			return TextRef.ui("harbor.depart_no_food")
		if short_water and not short_food:
			return TextRef.ui("harbor.depart_no_water")
		return TextRef.ui("harbor.depart_no_supply")
	return null
