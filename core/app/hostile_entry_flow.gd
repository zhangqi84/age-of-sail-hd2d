# K13 敌对入港事件207C1与王宫敌对2FAE8（#318）。
# 需求：REQ-M06-SERVICE；出处：docs/research/hostile-entry-palace.md。
# 原版只有等待键，无取消；现代任一await读档使旧owner失效，即不再抽随机、不提交。
class_name HostileEntryFlow
extends RefCounted

const MESSAGES: Dictionary = {
	443: "dos-zh:MESSAGE.DAT:byte:0000302F",
	445: "dos-zh:MESSAGE.DAT:byte:0000308D",
	446: "dos-zh:MESSAGE.DAT:byte:000030A4",
	448: "dos-zh:MESSAGE.DAT:byte:000030C8",
	449: "dos-zh:MESSAGE.DAT:byte:000030DB",
	450: "dos-zh:MESSAGE.DAT:byte:000030EE",
	451: "dos-zh:MESSAGE.DAT:byte:0000310D",
	452: "dos-zh:MESSAGE.DAT:byte:00003138",
	838: "dos-zh:MESSAGE.DAT:byte:00005F85",
	839: "dos-zh:MESSAGE.DAT:byte:00005FA5",
	840: "dos-zh:MESSAGE.DAT:byte:00005FC6",
	841: "dos-zh:MESSAGE.DAT:byte:00005FEF",
	842: "dos-zh:MESSAGE.DAT:byte:00006000",
	843: "dos-zh:MESSAGE.DAT:byte:0000600F",
	845: "dos-zh:MESSAGE.DAT:byte:00006035",
}


static func message(code: int, args: Array = []) -> TextRef:
	var identifier: String = MESSAGES[code]
	return TextRef.of(StringName(identifier), args)


## 中文20A6A..20A8A：关系不足时的警告838（参数DS:08DE国名），随后照常进入设施。
static func warn(ctx: FlowContext, nation: int) -> void:
	await ctx.ui.show_text(message(838, [InvestigationText.nation(nation)]))


## 中文207C1..208B9：839→840(主角姓)→R150；被捕841/845后没收3/4现金、友好度+20；
## 逃脱842/843不改状态。调用方在此后跳过设施，回到20AA4的普通建筑尾部。
static func port_event(ctx: FlowContext, nation: int) -> void:
	var owner: GameState = ctx.state
	var hero: Person = ctx.services.economy.hero()
	if hero == null:
		ctx.services.economy.warn_unwired(&"app.hostile_entry_hero_missing")
		return
	# 契约 29（portrait-callsites.md 207C8/2080E/2089B）：839 由参谋说（右下，207DC 关窗）；
	# 840 换窗无头像；2080E 画主角（7F06）后分被捕/逃脱，逃脱关窗再开窗由参谋说 843。
	DialogPortrait.show_advisor(ctx)
	await ctx.ui.show_text(message(839))
	DialogPortrait.close(ctx)
	if ctx.state != owner:
		return
	await ctx.ui.show_text(message(840, [PubInvestigationFlow.last_name(hero)]))
	if ctx.state != owner:
		return
	ctx.ui.show_portrait(DialogPortrait.Kind.HERO)
	var draw: int = ctx.rng.main.roll(HostileEntryRules.ESCAPE_BOUND, &"app.city.hostile_escape")
	if HostileEntryRules.port_escape_score(hero.swordplay, hero.battle_level) >= draw:
		await ctx.ui.show_text(message(842))
		DialogPortrait.close(ctx)
		if ctx.state != owner:
			return
		DialogPortrait.show_advisor(ctx)
		await ctx.ui.show_text(message(843))
		DialogPortrait.close(ctx)
		return
	await ctx.ui.show_text(message(841))
	if ctx.state != owner:
		return
	await ctx.ui.show_text(message(845))
	DialogPortrait.close(ctx)
	if ctx.state != owner:
		return
	var economy: EconomyService = ctx.services.economy
	economy.add_money(
		-HostileEntryRules.port_confiscation(economy.get_money()), &"city.hostile_confiscation"
	)
	var world: WorldService = ctx.services.world
	var relation: int = world.get_hero_relation(nation)
	if relation >= 0:
		world.commit_hero_relation(
			nation, IntOps.u8(relation + HostileEntryRules.PORT_CAPTURE_RELATION_BONUS)
		)


## 中文2FCAF..2FCDC与2FAE8..2FC69：443(主角姓)后R150；被捕445、449..452后
## 没收4/5现金与存款、友好度写100；逃脱446/448不改状态。两路都不进王宫菜单。
## 两路的两段之间都有淡出、延时、淡入（UiPort.blackout），只是演出。
static func palace_event(ctx: FlowContext, nation: int) -> void:
	var owner: GameState = ctx.state
	var hero: Person = ctx.services.economy.hero()
	if hero == null:
		ctx.services.economy.warn_unwired(&"app.palace_hostility_hero_missing")
		return
	var surname: Variant = PubInvestigationFlow.last_name(hero)
	await ctx.ui.show_text(message(443, [surname]))
	if ctx.state != owner:
		return
	var draw: int = ctx.rng.main.roll(HostileEntryRules.ESCAPE_BOUND, &"app.palace.hostile_escape")
	if HostileEntryRules.palace_escape_score(hero.swordplay, hero.battle_level) >= draw:
		# 契约 29（2FC21/2FC4C）：446 主角说（2FC35 关窗），448 参谋说（2FC60 关窗）。
		# 两句之间原版淡出、延时 20×6、淡入（2FAE8 逃脱段）。
		for code: int in [446, 448]:
			if code == 446:
				ctx.ui.show_portrait(DialogPortrait.Kind.HERO)
			else:
				await ctx.ui.blackout(&"palace.escaped", HostileEntryRules.PALACE_ESCAPE_DELAY)
				if ctx.state != owner:
					return
				DialogPortrait.show_advisor(ctx)
			await ctx.ui.show_text(message(code))
			DialogPortrait.close(ctx)
			if ctx.state != owner:
				return
		return
	# 契约 29（2FB2F/2FB66）：445 主角说（2FB43 关窗）；7E60 国王窗说 449..452，由王宫父流程关窗。
	# 445 之后原版淡出、延时 15×6、淡入，再画国王像（2FAE8 被捕段）。
	for code: int in [445, 449, 450, 451, 452]:
		if code == 445:
			ctx.ui.show_portrait(DialogPortrait.Kind.HERO)
		elif code == 449:
			await ctx.ui.blackout(&"palace.captured", HostileEntryRules.PALACE_CAPTURE_DELAY)
			if ctx.state != owner:
				return
			ctx.ui.show_portrait(DialogPortrait.Kind.KING, nation)
		await ctx.ui.show_text(message(code, [surname] if code == 449 else []))
		if code == 445 or code == 452:
			DialogPortrait.close(ctx)
		if ctx.state != owner:
			return
	var economy: EconomyService = ctx.services.economy
	economy.add_money(
		HostileEntryRules.palace_money_delta(economy.get_money()), &"palace.hostile_confiscation"
	)
	var bank: Array[int] = HostileEntryRules.palace_bank_after(
		ctx.state.player.bank_hundreds, ctx.state.player.bank_remainder
	)
	economy.apply_world_bank(bank[0], bank[1])
	var world: WorldService = ctx.services.world
	world.commit_hero_relation(nation, HostileEntryRules.PALACE_CAPTURE_RELATION)
