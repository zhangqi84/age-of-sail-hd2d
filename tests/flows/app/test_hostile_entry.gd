# 需求：REQ-M06-SERVICE   验收：ACC-M06-DISPATCH
# #318 敌对入港207C1与王宫敌对2FAE8；走 PortFlow.default_facility 生产入口。
extends GutTest

const MSG: String = "show_text:dos-zh:MESSAGE.DAT:byte:%08X"


func context(answers: Array[Dictionary], relation: int) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = 0
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	NationDomain.location(state, 0).nation_id = 0
	NationDomain.fame(state).relations[0] = relation
	var hero: Person = ctx.services.economy.hero()
	hero.swordplay = 10
	hero.battle_level = 0
	state.player.money = 1000
	state.player.bank_hundreds = 10
	state.player.bank_remainder = 50
	return ctx


## 契约 29：右下立绘调用 [类别, 编号, 位置, 此前已显示的正文条数]。
func shot(kind: DialogPortrait.Kind, id: int, at: int) -> Array:
	return [kind, id, DialogPortrait.Slot.LOWER_RIGHT, at]


func portraits(ctx: FlowContext) -> Array[Array]:
	return (ctx.ui._interaction as ScriptedInteraction).portraits


func advisor(ctx: FlowContext) -> int:
	return DialogPortrait.advisor(ctx.state, DialogPortrait.Kind.ADVISOR_MATE_FIRST)


func msg(offset: int) -> Dictionary:
	return {"expect": MSG % offset}


## 在主随机上找出满足顺序抽签条件的种子；pred收到一个新GameRng并自行按原顺序抽。
func find_seed(pred: Callable) -> int:
	for seed: int in range(1, 200000):
		if pred.call(GameRng.create_main(seed)):
			return seed
	fail_test("找不到满足条件的种子")
	return 0


func run_entry(ctx: FlowContext, seed: int, building: int) -> void:
	ctx.state.rng.main.seed_state = seed
	ctx.rng.main.set_trace(true)
	await PortFlow.default_facility(ctx, 0, building)


func tags(ctx: FlowContext) -> Array[StringName]:
	var result: Array[StringName] = []
	for entry: RngTraceEntry in ctx.rng.main.trace():
		result.append(entry.tag)
	return result


## ACC-M06-DISPATCH-C08
func test_warning_admits_facility_after_message_838() -> void:
	var seed: int = find_seed(func(r: GameRng) -> bool: return r.roll(3, &"") != 0)
	var ctx: FlowContext = context([msg(0x5F85), {"expect": "facility.market", "choose": 255}], 10)
	await run_entry(ctx, seed, 0)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	var nation_ref: TextRef = input.texts[0].args[0]
	assert_eq(nation_ref.id, InvestigationText.nation(0).id)
	assert_eq(tags(ctx), [&"app.city.hostile_gate"] as Array[StringName])
	assert_eq(ctx.state.player.money, 1000)


## ACC-M06-DISPATCH-C08
func test_hostile_event_capture_confiscates_and_skips_facility() -> void:
	var seed: int = find_seed(
		func(r: GameRng) -> bool:
			return r.roll(3, &"") == 0 and r.roll(100, &"") > 30 and r.roll(150, &"") > 10
	)
	var ctx: FlowContext = context([msg(0x5FA5), msg(0x5FC6), msg(0x5FEF), msg(0x6035)], 10)
	await run_entry(ctx, seed, 0)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq(ctx.state.player.money, 250)
	assert_eq(NationDomain.fame(ctx.state).relations[0], 30)
	# 207C8 参谋说 839，840 无头像，2080E 主角头像到 845 后关窗。
	assert_eq(
		portraits(ctx),
		[
			shot(DialogPortrait.Kind.ADVISOR_MATE_FIRST, advisor(ctx), 0),
			shot(DialogPortrait.Kind.NONE, -1, 1),
			shot(DialogPortrait.Kind.HERO, -1, 2),
			shot(DialogPortrait.Kind.NONE, -1, 4)
		]
	)
	assert_eq(
		tags(ctx),
		(
			[&"app.city.hostile_gate", &"app.city.hostile_event", &"app.city.hostile_escape"]
			as Array[StringName]
		)
	)


## ACC-M06-DISPATCH-C08
func test_hostile_event_escape_keeps_state() -> void:
	var seed: int = find_seed(
		func(r: GameRng) -> bool:
			return r.roll(3, &"") == 0 and r.roll(100, &"") > 30 and r.roll(150, &"") <= 10
	)
	var ctx: FlowContext = context([msg(0x5FA5), msg(0x5FC6), msg(0x6000), msg(0x600F)], 10)
	await run_entry(ctx, seed, 0)
	assert_eq(
		portraits(ctx),
		[
			shot(DialogPortrait.Kind.ADVISOR_MATE_FIRST, advisor(ctx), 0),
			shot(DialogPortrait.Kind.NONE, -1, 1),
			shot(DialogPortrait.Kind.HERO, -1, 2),
			shot(DialogPortrait.Kind.NONE, -1, 3),
			shot(DialogPortrait.Kind.ADVISOR_MATE_FIRST, advisor(ctx), 3),
			shot(DialogPortrait.Kind.NONE, -1, 4)
		],
		"842 主角说；关窗再开窗由参谋说 843（2089B）"
	)
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)
	assert_eq(ctx.state.player.money, 1000)
	assert_eq(NationDomain.fame(ctx.state).relations[0], 10)


## ACC-M06-DISPATCH-C08
func test_palace_capture_confiscates_money_bank_and_sets_relation() -> void:
	var seed: int = find_seed(
		func(r: GameRng) -> bool: return r.roll(100, &"") > 10 and r.roll(150, &"") > 10
	)
	var ctx: FlowContext = context(
		[msg(0x302F), msg(0x308D), msg(0x30DB), msg(0x30EE), msg(0x310D), msg(0x3138)], 10
	)
	await run_entry(ctx, seed, 5)
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)
	assert_eq(ctx.state.player.money, 200)
	assert_eq(ctx.state.player.bank_hundreds, 2)
	assert_eq(ctx.state.player.bank_remainder, 10)
	assert_eq(NationDomain.fame(ctx.state).relations[0], 100)
	# 2FB2F 主角说 445；2FB66 国王窗说 449..452。
	assert_eq(
		portraits(ctx),
		[
			shot(DialogPortrait.Kind.HERO, -1, 1),
			shot(DialogPortrait.Kind.NONE, -1, 2),
			shot(DialogPortrait.Kind.KING, 0, 2),
			shot(DialogPortrait.Kind.NONE, -1, 6)
		]
	)
	assert_eq(
		tags(ctx), [&"app.palace.hostile_gate", &"app.palace.hostile_escape"] as Array[StringName]
	)
	# 2FAE8：445 之后淡出、延时 15×6、淡入，再画国王像说 449；演出不取随机（tags 不变）。
	assert_eq(
		(ctx.ui._interaction as ScriptedInteraction).blackouts,
		[[&"palace.captured", HostileEntryRules.PALACE_CAPTURE_DELAY, 2]]
	)


## ACC-M06-DISPATCH-C08
func test_palace_escape_skips_menu_without_changes() -> void:
	var seed: int = find_seed(
		func(r: GameRng) -> bool: return r.roll(100, &"") > 10 and r.roll(150, &"") <= 10
	)
	var ctx: FlowContext = context([msg(0x302F), msg(0x30A4), msg(0x30C8)], 10)
	await run_entry(ctx, seed, 5)
	# 2FC21 主角说 446，2FC4C 参谋说 448。
	assert_eq(
		portraits(ctx),
		[
			shot(DialogPortrait.Kind.HERO, -1, 1),
			shot(DialogPortrait.Kind.NONE, -1, 2),
			shot(DialogPortrait.Kind.ADVISOR_MATE_FIRST, advisor(ctx), 2),
			shot(DialogPortrait.Kind.NONE, -1, 3)
		]
	)
	# 446 与 448 之间淡出、延时 20×6、淡入。
	assert_eq(
		(ctx.ui._interaction as ScriptedInteraction).blackouts,
		[[&"palace.escaped", HostileEntryRules.PALACE_ESCAPE_DELAY, 2]]
	)
	assert_eq(HostileEntryRules.PALACE_CAPTURE_DELAY, 90)
	assert_eq(HostileEntryRules.PALACE_ESCAPE_DELAY, 120)
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)
	assert_eq(ctx.state.player.money, 1000)
	assert_eq(ctx.state.player.bank_hundreds, 10)
	assert_eq(NationDomain.fame(ctx.state).relations[0], 10)


class ReloadOnText:
	extends ScriptedInteraction
	# 弱引用：ctx.ui持有本对象，强引用会成环泄漏。
	var ctx: WeakRef
	var at: int = 0

	func show_text(ref: TextRef) -> Choice:
		var answer: Choice = await super.show_text(ref)
		at -= 1
		var owner: FlowContext = ctx.get_ref()
		if at == 0 and owner != null:
			owner.state = GameState.from_dict(owner.state.to_dict())
		return answer


## ACC-M06-DISPATCH-C08
func test_reload_during_capture_message_does_not_commit_to_either_state() -> void:
	var seed: int = find_seed(
		func(r: GameRng) -> bool:
			return r.roll(3, &"") == 0 and r.roll(100, &"") > 30 and r.roll(150, &"") > 10
	)
	var ctx: FlowContext = context([], 10)
	var input: ReloadOnText = ReloadOnText.new(
		[msg(0x5FA5), msg(0x5FC6), msg(0x5FEF), msg(0x6035)], fail_test
	)
	input.ctx = weakref(ctx)
	input.at = 4
	ctx.ui._interaction = input
	var old: GameState = ctx.state
	await run_entry(ctx, seed, 0)
	assert_ne(ctx.state, old)
	assert_eq(old.player.money, 1000)
	assert_eq(ctx.state.player.money, 1000)
	assert_eq(NationDomain.fame(ctx.state).relations[0], 10)
