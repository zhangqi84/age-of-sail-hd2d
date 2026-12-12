# #326 C：中文MENU28第2项“战斗”16221→15FF0→1617E，见sea-player-attack.md。
# 入口本身不抽随机、不推进时间；开战后与敌方来袭共用CombatService，玩家为攻方。
class_name SeaAttackFlow
extends RefCounted

const MESSAGES: Dictionary = {
	778: "dos-zh:MESSAGE.DAT:byte:000057C1",
	781: "dos-zh:MESSAGE.DAT:byte:00005810",
	782: "dos-zh:MESSAGE.DAT:byte:0000581F",
}


static func message(id: int) -> TextRef:
	var identifier: String = MESSAGES[id]
	return TextRef.of(StringName(identifier))


static func run(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	if not SeaAttackRules.daytime(owner.calendar):
		await ctx.ui.show_text(message(781))
		return _finish(ctx, owner)
	while ctx.state == owner:
		var target: Fleet = await choose_target(ctx)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if target == null:
			return FlowResult.make()
		# 1626B..16298：同胞问“否”回16236重新选目标。
		if SeaAttackRules.compatriot(owner, owner.person(target.admiral_id)):
			var answer: Choice = await _confirm_compatriot(ctx)
			if ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if answer.cancelled or answer.value == 0:
				continue
		return await _battle(ctx, target)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 目标已选定（点船快捷环）后的部分：人物窗确认（16016）→同胞确认（1626B）→开战。玩家答“否”不开战。
static func engage(ctx: FlowContext, target: Fleet) -> FlowResult:
	var owner: GameState = ctx.state
	if not await _confirm_person(ctx, target.admiral_id):
		return _finish(ctx, owner)
	if SeaAttackRules.compatriot(owner, owner.person(target.admiral_id)):
		var answer: Choice = await _confirm_compatriot(ctx)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled or answer.value == 0:
			return FlowResult.make()
	return await _battle(ctx, target)


## 15FF0：扫描→列表选人→人物窗确认；确认“否”重新扫描。无候选印778返回null。
static func choose_target(ctx: FlowContext) -> Fleet:
	var owner: GameState = ctx.state
	while ctx.state == owner:
		var fleets: Array[Fleet] = SeaAttackRules.candidates(owner)
		if fleets.is_empty():
			await ctx.ui.show_text(message(778))
			return null
		var options: Array[MenuOption] = []
		var portraits: Dictionary[int, int] = {}
		for index: int in fleets.size():
			var admiral: Person = owner.person(fleets[index].admiral_id)
			options.append(MenuOption.make(index, InformationText.person_name(admiral)))
			portraits[index] = admiral.id
		var targets: MenuSpec = MenuSpec.make(&"sea.attack.target", options)
		targets.context["portrait_ids"] = portraits
		var answer: Choice = await ctx.ui.choose(targets)
		if ctx.state != owner or answer.cancelled:
			return null
		if answer.value < 0 or answer.value >= fleets.size():
			continue
		var target: Fleet = fleets[answer.value]
		if await _confirm_person(ctx, target.admiral_id):
			return target
	return null


## 16016..1602D：21A39他方人物窗（模式0Fh）后问是否。
static func _confirm_person(ctx: FlowContext, person_id: int) -> bool:
	var owner: GameState = ctx.state
	var person: Person = owner.person(person_id)
	if person == null:
		return false
	if ctx.services.fleet != null:
		var spec: InfoPanelSpec = ctx.services.fleet.build_information_panel(
			&"sea.attack.person", ctx.services.fleet.get_person_info(person_id, false)
		)
		if spec != null:
			await ctx.ui.choose(spec)
			if ctx.state != owner:
				return false
	# A2 海上 13：HD 皮肤的确认卡写完整问句；经典皮肤照旧以人名为题。
	var asked: TextRef = InformationText.person_name(person)
	var card: ConfirmCardSpec = DialogPortrait.advisor_card(
		owner, TextRef.ui("sea.attack.confirm", [asked])
	)
	# RC-393：主动开战的问句期间按遭遇中处理（齿轮“返回标题画面”灰掉，与被袭三处一致）。
	CombatService.mark_encounter(ctx, true)
	var answer: Choice = await ctx.ui.confirm(asked, card)
	CombatService.mark_encounter(ctx, false)
	return ctx.state == owner and not answer.cancelled and answer.value != 0


## 1626B：同胞确认。打同胞有损失，卡上默认选“否”。
static func _confirm_compatriot(ctx: FlowContext) -> Choice:
	var question: TextRef = message(782)
	CombatService.mark_encounter(ctx, true)
	var answer: Choice = await ctx.ui.confirm(
		question, DialogPortrait.advisor_card(ctx.state, question, true)
	)
	CombatService.mark_encounter(ctx, false)
	return answer


static func _battle(ctx: FlowContext, target: Fleet) -> FlowResult:
	if not ctx.services.combat is CombatService:
		Diagnostics.warn(&"voyage.attack_combat_unwired")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = ctx.state.player_fleet().uid
	setup.defender_fleet_uid = target.uid
	# RC-200：游标未知时按对手舰队槽，免得战前剧情 D1 取消、章节停住。
	var world: WorldService = ctx.services.world as WorldService
	var assumed: bool = world != null and world.assume_dispatch_slot(target.slot)
	var outcome: BattleOutcome = await (ctx.services.combat as CombatService).run_battle(ctx, setup)
	if world != null:
		world.release_dispatch_slot(target.slot, assumed)
	var result: FlowResult = outcome.flow_result
	result.data["battle_result"] = outcome.result_code
	return result


static func _finish(ctx: FlowContext, owner: GameState) -> FlowResult:
	return (
		FlowResult.make() if ctx.state == owner else FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	)
