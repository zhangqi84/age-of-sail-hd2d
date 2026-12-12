# 需求：REQ-M08-EXPLORE、REQ-M06-SERVICE   验收：ACC-M08-EXPLORE、ACC-M06-DISPATCH
# #319 建筑7教学：经 PortFlow.default_facility 进入制图学者与类别2/3居民。
extends GutTest


func context(answers: Array[Dictionary], category: int) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	for resident: Notable in state.notables:
		resident.port_id = 99
		resident.category = 255
	state.notables[0].port_id = 0
	state.notables[0].category = category
	state.notables[0].contract_condition_4 = false
	state.world.current_port_id = 0
	state.player.money = 50000
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var hero: Person = ctx.services.economy.hero()
	for ability: String in ["leadership", "seamanship", "knowledge", "intuition", "courage"]:
		hero.set(ability, 90)
	hero.charm = 100
	hero.skills.assign(["negotiation"])
	return ctx


func hero(ctx: FlowContext) -> Person:
	return ctx.services.economy.hero()


func say(code: int) -> Dictionary:
	return {"expect": "show_text:" + String(SkillTeachingFlow.message(code).id)}


func yes(code: int) -> Dictionary:
	return {"expect": "confirm:" + String(SkillTeachingFlow.message(code).id), "choose": 1}


func no(code: int) -> Dictionary:
	return {"expect": "confirm:" + String(SkillTeachingFlow.message(code).id), "choose": 0}


## 每次 show_text 的原消息号（按稳定ID反查）。
func shown(ctx: FlowContext) -> Array[int]:
	var result: Array[int] = []
	for ref: TextRef in (ctx.ui._interaction as ScriptedInteraction).texts:
		for code: int in SkillTeachingFlow.MESSAGES:
			if SkillTeachingFlow.MESSAGES[code] == String(ref.id):
				result.append(code)
	return result


func finish(ctx: FlowContext) -> void:
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C32
func test_cartographer_teaches_for_charm_price_and_disables_option() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "world.cartographer", "choose": 1},
			say(501),
			say(503),
			yes(505),
			{"expect": "world.cartographer", "cancelled": true}
		],
		1
	)
	await PortFlow.default_facility(ctx, 0, 7)
	finish(ctx)
	assert_eq(shown(ctx), [501, 503] as Array[int])
	var price_ref: TextRef = (ctx.ui._interaction as ScriptedInteraction).texts[1]
	var fee: int = price_ref.args[0]
	assert_eq(fee, 43800)
	assert_eq(ctx.state.player.money, 50000 - 43800)
	assert_eq(hero(ctx).skills, ["negotiation", "cartography"] as Array[String])
	var menus: Array[MenuSpec] = (ctx.ui._interaction as ScriptedInteraction).menus
	assert_false(menus[1].options[1].enabled)


## ACC-M08-EXPLORE-C32
func test_cartographer_shortfall_names_menu43_label_without_price() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "world.cartographer", "choose": 1},
			say(501),
			say(502),
			{"expect": "world.cartographer", "cancelled": true}
		],
		1
	)
	hero(ctx).knowledge = 74
	await PortFlow.default_facility(ctx, 0, 7)
	finish(ctx)
	assert_eq(shown(ctx), [501, 502] as Array[int])
	var label: TextRef = (ctx.ui._interaction as ScriptedInteraction).texts[1].args[0]
	assert_eq(label.id, &"dos-zh:MENU.DAT:byte:0000062E")
	assert_eq(ctx.state.player.money, 50000)
	assert_false(hero(ctx).skills.has("cartography"))


## ACC-M08-EXPLORE-C32
func test_cartographer_insufficient_money_and_decline_do_not_commit() -> void:
	var menu: Dictionary = {"expect": "world.cartographer", "choose": 1}
	var close: Dictionary = {"expect": "world.cartographer", "cancelled": true}
	var poor: FlowContext = context([menu, say(501), say(503), say(504), close], 1)
	poor.state.player.money = 43799
	await PortFlow.default_facility(poor, 0, 7)
	finish(poor)
	assert_eq(shown(poor), [501, 503, 504] as Array[int])
	assert_eq(poor.state.player.money, 43799)

	var declined: FlowContext = context([menu, say(501), say(503), no(505), close], 1)
	declined.state.player.money = 43800
	await PortFlow.default_facility(declined, 0, 7)
	finish(declined)
	assert_eq(declined.state.player.money, 43800)
	assert_false(hero(declined).skills.has("cartography"))


## ACC-M06-DISPATCH-C13
func test_survey_resident_teaches_after_farewell() -> void:
	var ctx: FlowContext = context([yes(750), say(503), yes(505), say(753)], 2)
	await PortFlow.default_facility(ctx, 0, 7)
	finish(ctx)
	assert_eq(shown(ctx), [503, 753] as Array[int])
	# 契约 29：教学前 7EAC 画居民（32FD0），教学结束收起。
	var portraits: Array[Array] = (ctx.ui._interaction as ScriptedInteraction).portraits
	var lower: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
	assert_eq(portraits.size(), 2)
	assert_eq(portraits[0], [DialogPortrait.Kind.RESIDENT, ctx.state.notables[0].id, lower, 0])
	var closed: DialogPortrait.Kind = portraits[1][0]
	assert_eq(closed, DialogPortrait.Kind.NONE)
	assert_eq(ctx.state.player.money, 50000 - 43800)
	assert_eq(hero(ctx).skills, ["negotiation", "survey"] as Array[String])


## ACC-M06-DISPATCH-C13
func test_gunnery_resident_decline_says_farewell_without_commit() -> void:
	var ctx: FlowContext = context([yes(743), say(503), no(748), say(749)], 3)
	await PortFlow.default_facility(ctx, 0, 7)
	finish(ctx)
	assert_eq(shown(ctx), [503, 749] as Array[int])
	assert_eq(ctx.state.player.money, 50000)
	assert_eq(hero(ctx).skills, ["negotiation"] as Array[String])


## ACC-M06-DISPATCH-C13
func test_resident_known_skill_shortfall_and_poverty_paths() -> void:
	var known: FlowContext = context([yes(750), say(751), say(753)], 2)
	hero(known).skills.assign(["survey"])
	await PortFlow.default_facility(known, 0, 7)
	finish(known)
	assert_eq(shown(known), [751, 753] as Array[int])

	var short: FlowContext = context([yes(743), say(745), say(749)], 3)
	hero(short).courage = 79
	await PortFlow.default_facility(short, 0, 7)
	finish(short)
	assert_eq(shown(short), [745, 749] as Array[int])
	var args: Array = (short.ui._interaction as ScriptedInteraction).texts[0].args
	var label: TextRef = args[0]
	assert_eq(label.id, &"ui:information.courage")
	var minimum: int = args[1]
	assert_eq(minimum, 80)

	var poor: FlowContext = context([yes(750), say(503), say(504), say(753)], 2)
	poor.state.player.money = 100
	await PortFlow.default_facility(poor, 0, 7)
	finish(poor)
	assert_eq(shown(poor), [503, 504, 753] as Array[int])
	assert_eq(poor.state.player.money, 100)


## ACC-M06-DISPATCH-C13
func test_resident_first_question_declined_only_says_farewell() -> void:
	var ctx: FlowContext = context([no(743), say(749)], 3)
	await PortFlow.default_facility(ctx, 0, 7)
	finish(ctx)
	assert_eq(shown(ctx), [749] as Array[int])
