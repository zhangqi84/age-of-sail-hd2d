# K13/K09 · 港口入口预处理：离队劝阻
# 需求：REQ-M07-PEOPLE   合同：MOD07-A:harbor-departure、MOD07:C:DOS-EN:RULE:loyalty-consumer
# 原版：EN MAIN.EXE 1E5F:A96F（文件189791..190311，普通港口Harbor处理器入口段2E55F..2E766），
# 在Harbor问候与菜单（2E767）之前执行。确认框只有是/否：Esc按否，任一否即解雇，
# 不是静默放弃；读档使旧owner失效时立即返回LOAD_REQUESTED。
class_name HarborDepartureFlow
extends RefCounted

## EN 2E58F..2E59B：tick<=18（6:00前）或>=54（18:00后）才抽前段敌港演员R3。
const NIGHT_UNTIL_TICK: int = 18
const NIGHT_FROM_TICK: int = 54
const ACTOR_GATE_BOUND: int = 3
## EN 2E677..2E682：R(4-(性格&3))，域为4/3/2/1。
const PERSONALITY_BOUND_BASE: int = 4
## MESSAGE.DAT 798..801（中文稳定ID见FacilityText.IDS）。
const MESSAGE_STAY: int = 798
const MESSAGE_ASK_KEEP: int = 799
const MESSAGE_SELF_ASK: int = 800
const MESSAGE_RAISE: int = 801


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var owner: GameState = ctx.state
	# EN 2E568..2E574：补给港100..129走另一分支，整段跳过（不抽R3也不劝阻）。
	if NationDomain.ordinal(ctx.data, port_id) >= NationDomain.REGULAR_PORTS:
		return FlowResult.make()
	var tick: int = owner.calendar.tick
	if tick <= NIGHT_UNTIL_TICK or tick >= NIGHT_FROM_TICK:
		# 合同random_order：Harbor演员R3可先于离队R(4-P)。控制国<6、封锁位与
		# 2E5DF..641演员初始化只影响敌港演员，均汇合2E643，不是离队门。
		# 缺口 #12：中文2FD9:8993..89F0 R3==0、控制国<6且封锁主角国时，敌港守卫撤回门边。
		if ctx.rng.main.roll(ACTOR_GATE_BOUND, &"harbor.entry.actor_gate") == 0:
			_withdraw_guards(ctx, port_id)
	# EN 2E643：候选表在扫描前一次性建立，期间解雇不重建。
	var candidates: Array[int] = RosterRules.auto_captain_candidates(owner)
	for identity: int in candidates:
		var person: Person = owner.person(identity)
		if person == null or person.loyalty >= RosterRules.HARBOR_LOYALTY_FLOOR:
			continue
		var bound: int = PERSONALITY_BOUND_BASE - (person.affinity_group & 3)
		# 合同：随机在工资过滤之前；工资>=19时仍已消耗本次随机。
		if ctx.rng.main.roll(bound, &"harbor.departure.personality") != 0:
			continue
		# EN 2E693..2E75F：名册升序扫描所有同ID槽，重复槽可重复询问/解雇。
		for slot: int in mini(RosterRules.CAPACITY, owner.party.person_ids.size()):
			if owner.party.person_ids[slot] != identity:
				continue
			if owner.party.wages_tens[slot] >= RosterRules.HARBOR_WAGE_LIMIT:
				continue
			var kept: int = await _ask(ctx, owner, person, slot)
			if kept < 0:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if kept == 1:
				ctx.services.fleet.retain_departing(slot)
			else:
				# EN 2E3C3：只移除第一个同ID名册槽，留在当前港口。
				ctx.services.fleet.dismiss(identity)
	return FlowResult.make()


static func _withdraw_guards(ctx: FlowContext, port_id: int) -> void:
	var walk: CityWalkState = (
		ctx.services.city.get_walk_state() if ctx.services.city != null else null
	)
	var location: PortLocation = NationDomain.location(ctx.state, port_id)
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	if walk == null or walk.port_id != port_id or location == null or hero == null:
		return
	var nation: NationState = NationDomain.nation(ctx.state, location.nation_id)
	if (
		nation == null
		or location.nation_id >= NationDomain.KINGDOMS
		or hero.nation_id < 0
		or hero.nation_id >= nation.blockaded.size()
		or not nation.blockaded[hero.nation_id]
	):
		return
	CityActorRules.withdraw_harbor_guards(walk.map, walk.actors)


## A3 码-01（主导 11-20）：加薪一步改问句卡——左放伙伴头像，标题写伙伴名，正文是原台词 801，
## 下面一行“现薪 ×× 金币 → 新薪 ×× 金币”；金额不在标题里重复。只读，作答不变。
static func wage_card(person: Person, offer: TextRef, wage_tens: int) -> ConfirmCardSpec:
	var card: ConfirmCardSpec = ConfirmCardSpec.question(offer, &"", person)
	card.title_text = InformationText.person_name(person)
	card.footnote = TextRef.ui("harbor.wage.change", [wage_tens * 10, (wage_tens + 1) * 10])
	return card


## 返回1=两次都接受，0=任一拒绝，-1=读档使旧状态失效。
## 契约 29（portrait-callsites.md 2DA7D/2DA96/2DAD0）：留港的船员自己说 31Eh、321h，参谋（副官优先）
## 问是否挽留；每句后关窗（2DA91、2DAC5、2DAF6）。
static func _ask(ctx: FlowContext, owner: GameState, person: Person, slot: int) -> int:
	DialogPortrait.show_person(ctx, person.id)
	await ctx.ui.show_text(FacilityText.message(MESSAGE_STAY))
	DialogPortrait.close(ctx)
	if ctx.state != owner:
		return -1
	# EN 2E6D8：发言者就是候选人时用800，否则799带候选人首名。
	var question: TextRef = (
		FacilityText.message(MESSAGE_SELF_ASK)
		if RosterRules.spokesman(owner) == person.id
		else FacilityText.message(MESSAGE_ASK_KEEP, [InformationText.person_first(person)])
	)
	DialogPortrait.show_advisor(ctx)
	var intervene: Choice = await ctx.ui.confirm(question)
	DialogPortrait.close(ctx)
	if ctx.state != owner:
		return -1
	if intervene.value == 0:
		return 0
	# EN 2E71B..2E72C：报价为(名册槽工资字节+1)*10枚金币。
	DialogPortrait.show_person(ctx, person.id)
	var offer: TextRef = FacilityText.message(
		MESSAGE_RAISE, [(owner.party.wages_tens[slot] + 1) * 10]
	)
	var card: ConfirmCardSpec = wage_card(person, offer, owner.party.wages_tens[slot])
	var raise: Choice = await ctx.ui.confirm(offer, card)
	DialogPortrait.close(ctx)
	if ctx.state != owner:
		return -1
	return 1 if raise.value != 0 else 0
