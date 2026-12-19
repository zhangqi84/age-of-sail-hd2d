# 返回映射：原人物FF→CANCELLED，子菜单FF回列表；Hire raw0成功回列表、raw1拒绝留子菜单，不直译顶层结果。
# MOD06 pub.meet/MOD07 hire：列表取消回设施；子菜单取消回列表。
# 请客先扣款再忠诚；聘用预检→R20→R3→接受后名册提交，无预付工资。
class_name PubMeetFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while d.valid():
		var options: Array[MenuOption] = []
		var listed: Array[int] = candidates(ctx, port_id)
		for identifier: int in listed:
			var person: Person = ctx.state.person(identifier)
			var option: MenuOption = MenuOption.make(identifier, person.first_name)
			if _shares_first_name(ctx, listed, identifier):
				# RC-179 现代化改动（DEC-MODERNIZE）：原版名单只列名，同名的人（如热那亚两位安德鲁）
				# 选之前分不出；同名时附注姓氏。
				option.note = TextRef.ui(
					"pub.person_surname", [TextRef.of(StringName(person.last_name_text_id))]
				)
			# RC-068（DEC-MODERNIZE）：酒馆名单同旅馆，已在我方舰队的人标出来；同名附注优先。
			if option.note == null:
				option.note = LodgeGossipFlow.note(ctx, identifier)
			options.append(option)
		if options.is_empty():
			await _nobody(ctx)
			return d.result()
		var target: Choice = await cursor.choose(ctx, roster(ctx, port_id, listed, options))
		if not d.valid():
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if target.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if not candidates(ctx, port_id).has(target.value):
			continue
		var person: Person = ctx.state.person(target.value)
		if (
			person.fleet_link == Person.FleetLink.FLEET
			and person.fleet_uid == ctx.state.player_fleet().uid
		):
			# 继承visibility：同舰队可列出，但动作菜单不开放。
			# RC-068（DEC-MODERNIZE）：原版点了没有任何反应；照旅馆说一句队友的回话，取定句不取随机。
			DialogPortrait.show_person(ctx, target.value)
			await ctx.ui.show_text(TextRef.of(LodgeGossipFlow.CREW_REPLIES[0]))
			DialogPortrait.close(ctx)
			continue
		# 契约 29（portrait-callsites.md 2BB1E）：选人后对方画在右下，交谈、请客、雇用期间一直在场，
		# 子菜单返回后 2BB2D 关窗。任务门（2B5A4/2B6BF/2B92A）画的也是此人。
		DialogPortrait.show_person(ctx, target.value)
		# A3 酒-08（分镜 4.7，同旅-03）：人物卡上的“请客／交谈／雇用”钮直接作答，做一次回名单；
		# 经典皮肤或直接选行时照旧问子菜单。
		var card_action: int = PickListSpec.action_of(target)
		var action_result: FlowResult = (
			await person_menu(ctx, port_id, target.value)
			if card_action < 0
			else await _card_action(ctx, port_id, target.value, card_action)
		)
		DialogPortrait.close(ctx)
		if not d.valid():
			return d.result()
		if action_result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return action_result
	return d.result()


## A3 酒-08（分镜 4.7，同旅-03 定稿帧 05）：名单加人物卡。行值是人物 id，行字段同旅馆（全名、国籍、
## 年龄、航海水平、“已在船队”纸签）；卡内三个钮与人物子菜单同序：请客（附一杯价钱）、交谈、雇用。
static func roster(
	ctx: FlowContext, port_id: int, listed: Array[int], options: Array[MenuOption]
) -> PickListSpec:
	var spec: PickListSpec = PickListSpec.make_pick(&"pub.person", options, &"person")
	for identifier: int in listed:
		var row: Dictionary = LodgeGossipFlow.person_row(ctx.state.person(identifier))
		if LodgeGossipFlow.note(ctx, identifier) != null:
			row["tag"] = TextRef.ui("lodge.card.in_fleet")
		spec.rows.append(row)
	spec.actions = actions(ctx, port_id)
	return spec


## 人物子菜单（也是人物卡钮）：请客、交谈、雇用。
static func actions(ctx: FlowContext, port_id: int) -> Array[MenuOption]:
	var price: int = _drink_price(ctx, port_id)
	var result: Array[MenuOption] = []
	for index: int in 3:
		var option: MenuOption = MenuOption.make(index, TextRef.ui("pub.person_action", [index]))
		if index == 0 and price > 0:
			# RC-168 现代化改动（DEC-MODERNIZE）：“请客”附注一杯的价钱，扣钱前就知道。
			option.note = TextRef.ui("pub.treat_price", [price])
		result.append(option)
	return result


static func _drink_price(ctx: FlowContext, port_id: int) -> int:
	var port: PortState = ctx.state.port(port_id)
	return 0 if port == null else ctx.data.pub_drink_price(port.drink_selector)


## 人物卡钮做一次；任务截取或雇用成功等要离开名单的结果原样交回。
static func _card_action(ctx: FlowContext, port_id: int, person_id: int, value: int) -> FlowResult:
	var outcome: FlowResult = await act(FacilityDialog.new(ctx), port_id, person_id, value)
	return outcome if outcome != null else FlowResult.make()


static func person_menu(ctx: FlowContext, port_id: int, person_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while d.valid():
		var menu: MenuSpec = MenuSpec.make(&"pub.person.action", actions(ctx, port_id))
		menu.context["person_id"] = person_id
		var action: Choice = await cursor.choose(ctx, menu)
		if not d.valid():
			return d.result()
		if action.cancelled:
			return d.result(true)
		var outcome: FlowResult = await act(d, port_id, person_id, action.value)
		if outcome != null:
			return outcome
	return d.result()


## 请客（0）、交谈（1）、雇用（2）做一次。返回空表示留在人物子菜单；否则离开子菜单并交回这个结果。
static func act(d: FacilityDialog, port_id: int, person_id: int, value: int) -> FlowResult:
	var ctx: FlowContext = d.ctx
	var services: Services = d.services
	var price: int = _drink_price(ctx, port_id)
	# CH2B6A0/2B908：交谈/招募在普通业务前截取；不是另造SNR命令。
	if value in [1, 2] and services.story != null and TaskNativeFlow.matches(ctx, person_id):
		var task: FlowResult = await TaskNativeFlow.action(ctx, person_id)
		if task.kind != FlowResult.Kind.OK or not task.data.get("keep_menu", true):
			return task
		return null
	match value:
		0:
			if price > 0 and not ctx.services.economy.can_pay(price):
				# RC-168：原版钱不够时一声不响；改为说明一杯要多少钱。
				await ctx.ui.show_text(TextRef.ui("pub.treat_short", [price]))
			elif price > 0:
				ctx.services.economy.add_money(-price, &"pub.person_treat")
				if not d.valid():
					return d.result()
				# CH2B583先付饮费；即使之后拒买图也不退款、不加普通忠诚。
				if services.story != null and TaskNativeFlow.matches(ctx, person_id, true):
					var task: FlowResult = await TaskNativeFlow.action(ctx, person_id, true)
					if task.kind != FlowResult.Kind.OK or not task.data.get("keep_menu", true):
						return task
					return null
				ctx.services.fleet.pub_drink(person_id)
				# RC-168：原版付完钱不说话；改为说明花了多少。A3 酒-09（分镜 4.7）：走左下短讯，不进对白。
				var guest: TextRef = InformationText.person_name(ctx.state.person(person_id))
				ctx.events.emit(
					&"economy.fee_paid", {"what": "person_treat", "money": price, "name": guest}
				)
		1:
			var gossip: FlowResult = await PubGossipFlow.run(ctx, port_id, person_id)
			if gossip.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
				return gossip
		2:
			if await hire(ctx, person_id, port_id):
				return d.result()  # MOD07-A hire-commit：成功0回列表，拒绝1留子菜单。
	return null


## 同名按原文比较：两位安德鲁是两个不同的文本 ID，字面相同。取不到原文时退回比较 ID。
static func _shares_first_name(ctx: FlowContext, listed: Array[int], identifier: int) -> bool:
	var name: String = _first_name_key(ctx, identifier)
	for other: int in listed:
		if other != identifier and _first_name_key(ctx, other) == name:
			return true
	return false


static func _first_name_key(ctx: FlowContext, identifier: int) -> String:
	var text_id: String = ctx.state.person(identifier).first_name_text_id
	var original: String = ctx.data.original_name(text_id)
	return original if not original.is_empty() else text_id


## 2BA90 没人可见：右下先画随机脸（抽一次主随机），再画参谋，印 27h“没看见什么能人。”，2BAC9 关窗。
static func _nobody(ctx: FlowContext) -> void:
	ctx.ui.show_portrait(
		DialogPortrait.Kind.RANDOM, DialogPortrait.random_face(ctx.rng.main, &"pub.meet.nobody")
	)
	DialogPortrait.show_advisor(ctx)
	await PubUi.message(ctx, 39)
	DialogPortrait.close(ctx)


static func candidates(ctx: FlowContext, port_id: int) -> Array[int]:
	var pool: Array[int] = []
	pool.assign(ctx.data.pool(&"persons", &"original"))
	for identifier: int in ctx.services.economy.pub_session(port_id).extra_person_ids:
		if not pool.has(identifier) and ctx.data.has_id(&"persons", identifier):
			pool.append(identifier)
	var result: Array[int] = []
	var definition: PortDef = ctx.data.port(port_id)
	for identifier: int in pool:
		var person: Person = ctx.state.person(identifier)
		if person == null or identifier == ctx.state.player.hero_id:
			continue
		if not person.fleet_interaction_eligible or not person.pub_visible:
			continue
		var present: bool = person.port_id == port_id
		if person.fleet_link == Person.FleetLink.FLEET:
			var fleet: Fleet = ctx.state.fleet(person.fleet_uid)
			present = present or person.fleet_uid == ctx.state.player_fleet().uid
			if fleet != null and definition != null and fleet.status_condition_4:
				present = (
					present
					or (fleet.world_x == definition.world_x and fleet.world_y == definition.world_y)
				)
		if present:
			result.append(identifier)
	return result


static func hire(ctx: FlowContext, person_id: int, port_id: int) -> bool:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	# 契约 29（portrait-callsites.md 2B95B）：主角画在左上说 30h“哈啰，下次跟我们一起出海吧！”，
	# 2B96F 关窗后才判断能否雇用；对方仍在右下（2BB1E）。
	DialogPortrait.show_person(ctx, ctx.state.player.hero_id, DialogPortrait.Slot.UPPER_LEFT)
	await PubUi.message(ctx, 48)
	DialogPortrait.close(ctx, DialogPortrait.Slot.UPPER_LEFT)
	if not d.valid():
		return false
	var failure: int = WageRules.precheck(ctx.state, person_id, true)
	if failure != 0:
		await PubUi.message(ctx, failure)
		return false
	var person: Person = ctx.state.person(person_id)
	var rng: GameRng = ctx.rng.main
	if not ctx.data.pool(&"persons", &"original").has(person_id):
		rng = ctx.rng.ext
		ctx.rng.persist_ext = true
	if not WageRules.qualifies(
		person, ctx.services.economy.hero(), ctx.services.economy.bargain_rank(port_id), rng
	):
		await PubUi.message(ctx, 145)
		return false
	var quote: int = WageRules.quote(WageRules.candidate_score(person), rng)
	# RC-434：quote 是月薪，聘请当场不扣钱（RosterRules.recruit 只记名册，月结 fleet.pay_wages 才扣），
	# 不能用写“付款后剩余”的金额卡；纯问句卡只写月薪，不写后果说明（用户 11-12）。
	var card: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("confirm.wage_month", [quote]))
	var accepted: bool = await PubUi.confirm(ctx, 142, [quote], card)
	if not d.valid():
		return false
	if not accepted:
		await PubUi.message(ctx, 143)
		return false
	var recruited: bool = ctx.services.fleet.recruit(person_id, IntOps.div_trunc(quote, 10))
	if not d.valid():
		return false
	if recruited:
		await PubUi.message(ctx, 144)
		return true
	return false
