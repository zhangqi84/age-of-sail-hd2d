# TIME-7/FLEET-4：中文MENU28第1项“交涉”25C6D→25327，见sea-scout-negotiate.md。
# 不抽随机、不推进时间；只有对方来收拾主角（模式11）时由对方先开战，并关闭菜单。
class_name SeaNegotiateFlow
extends RefCounted

## MESSAGE 98h..A1h按目的0..11；D8h无目的；E1h无候选。
const LINES: Array[String] = [
	"dos-zh:MESSAGE.DAT:byte:00001661",
	"dos-zh:MESSAGE.DAT:byte:00001672",
	"dos-zh:MESSAGE.DAT:byte:00001685",
	"dos-zh:MESSAGE.DAT:byte:0000169C",
	"dos-zh:MESSAGE.DAT:byte:000016C2",
	"dos-zh:MESSAGE.DAT:byte:000016D7",
	"dos-zh:MESSAGE.DAT:byte:000016D7",
	"dos-zh:MESSAGE.DAT:byte:000016D7",
	"dos-zh:MESSAGE.DAT:byte:000016E6",
	"dos-zh:MESSAGE.DAT:byte:0000170F",
	"dos-zh:MESSAGE.DAT:byte:00001732",
	"dos-zh:MESSAGE.DAT:byte:0000173F",
]
## 敌意句：3 埋伏、4“浑蛋，知道我是谁吗！”、11 来收拾主角（说完开战）。
const HOSTILE_LINES: Array[int] = [3, 4, SeaScoutRules.HOSTILE]
const IDLE: String = "dos-zh:MESSAGE.DAT:byte:00001E17"
const NONE: String = "dos-zh:MESSAGE.DAT:byte:00001EAA"
const INVEST: int = 1
const TRADE: int = 2


## 25C6D：候选同“战斗”（5×5，无昼夜门）；无候选印E1h留在菜单；名单取消留在菜单。
## 返回data.close=true表示开战后要关闭MENU28。
static func run(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	while ctx.state == owner:
		var fleets: Array[Fleet] = SeaAttackRules.candidates(owner)
		if fleets.is_empty():
			await ctx.ui.show_text(TextRef.of(StringName(NONE)))
			return _finish(ctx, owner)
		var options: Array[MenuOption] = []
		var portraits: Dictionary[int, int] = {}
		for index: int in fleets.size():
			var admiral: Person = owner.person(fleets[index].admiral_id)
			options.append(MenuOption.make(index, InformationText.person_name(admiral)))
			portraits[index] = admiral.id
		var targets: MenuSpec = MenuSpec.make(&"voyage.negotiate.target", options)
		targets.context["portrait_ids"] = portraits
		var answer: Choice = await ctx.ui.choose(targets)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled or answer.value < 0 or answer.value >= fleets.size():
			return FlowResult.make()
		var result: FlowResult = await talk(ctx, fleets[answer.value])
		if ctx.state != owner or result.data.get("close", false) == true:
			return result
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 25327：剧情门→无目的→按目的说一句；模式11说完由对方开战（1617E）。
static func talk(ctx: FlowContext, fleet: Fleet) -> FlowResult:
	# A2 海上 11：交涉期间界面画遭遇卡（只影响表现）；对方开战前收起，海战自己的遭遇画面另出。
	SeaEncounterCue.show(ctx, fleet, &"talk")
	var result: FlowResult = await _talk(ctx, fleet)
	SeaEncounterCue.hide(ctx)
	return result


static func _talk(ctx: FlowContext, fleet: Fleet) -> FlowResult:
	var owner: GameState = ctx.state
	var person: Person = owner.person(fleet.admiral_id)
	# 契约 29（portrait-callsites.md 25366/25384/253C7）：对方提督画在右下（7F06），
	# 剧情门买图后 25370 关窗，其余分支说完 2547D 关窗，模式 11 关窗后开战。
	DialogPortrait.show_person(
		ctx, fleet.admiral_id, DialogPortrait.Slot.LOWER_RIGHT, &"voyage.negotiate.portrait"
	)
	if story_gate(ctx, person.id):
		var result: FlowResult = await TaskNativeFlow.buy_map(ctx)
		DialogPortrait.close(ctx)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
		return FlowResult.make()
	if fleet.objective == SeaScoutRules.NO_OBJECTIVE:
		await ctx.ui.show_text(
			TextRef.of(StringName(IDLE), [CombatText.nation(person.nation_id), _name(person)])
		)
		DialogPortrait.close(ctx)
		return _finish(ctx, owner)
	var mode: int = SeaScoutRules.negotiate_mode(owner, fleet)
	if mode < 0 or mode >= LINES.size():
		DialogPortrait.close(ctx)
		return _finish(ctx, owner)
	# RC-385：敌意句翻过去就开战，从这句起界面算在海战里（只影响“返回标题画面”能不能点）。
	# RC-393：不开战的两句敌意句（埋伏、“浑蛋”）也一样灰掉，与被袭三处一致。
	CombatService.mark_encounter(ctx, mode in HOSTILE_LINES)
	await ctx.ui.show_text(TextRef.of(StringName(LINES[mode]), _args(ctx, fleet, mode)))
	CombatService.mark_encounter(ctx, false)
	DialogPortrait.close(ctx)
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if mode != SeaScoutRules.HOSTILE:
		return FlowResult.make()
	SeaEncounterCue.hide(ctx)
	var result: FlowResult = await _battle(ctx, fleet)
	result.data["close"] = true
	return result


## 2534D..25378：公共剧情阶段非0、变量6==11且变量17为该人物时转2B34F买图。
static func story_gate(ctx: FlowContext, person_id: int) -> bool:
	if ctx.state.story.public_phase & 255 == 0:
		return false
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	return (
		TaskRules.number(bank, 6) == 11
		and (
			TaskNativeFlow.original(ctx, "person", IntOps.u8(TaskRules.number(bank, 17)))
			== person_id
		)
	)


static func _args(ctx: FlowContext, fleet: Fleet, mode: int) -> Array:
	if mode == INVEST or mode == TRADE:
		return [TaskUi.port(ctx, fleet.objective_argument)]
	if mode >= SeaScoutRules.HUNT_FIRST and mode <= SeaScoutRules.HUNT_LAST:
		var target: Person = ctx.state.person(IntOps.u8(fleet.objective_argument))
		if target == null:
			return ["", ""]
		return [CombatText.nation(target.nation_id), _name(target)]
	return []


## 25486..25492：1617E(AL=对方, DL=主角, BL=FF, 推FF)，对方为攻方；与来袭同参。
static func _battle(ctx: FlowContext, fleet: Fleet) -> FlowResult:
	if not ctx.services.combat is CombatService:
		Diagnostics.warn(&"voyage.negotiate_combat_unwired")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = fleet.uid
	setup.defender_fleet_uid = ctx.state.player_fleet().uid
	# RC-200：游标未知时按对手舰队槽，免得战前剧情 D1 取消、章节停住。
	var world: WorldService = ctx.services.world as WorldService
	var assumed: bool = world != null and world.assume_dispatch_slot(fleet.slot)
	var outcome: BattleOutcome = await (ctx.services.combat as CombatService).run_battle(ctx, setup)
	if world != null:
		world.release_dispatch_slot(fleet.slot, assumed)
	var result: FlowResult = outcome.flow_result
	result.data["battle_result"] = outcome.result_code
	return result


## 25389/25442：参数是Person记录起点，按%s只印首名C串。
static func _name(person: Person) -> Variant:
	return InformationText.person_first(person)


static func _finish(ctx: FlowContext, owner: GameState) -> FlowResult:
	return (
		FlowResult.make() if ctx.state == owner else FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	)
