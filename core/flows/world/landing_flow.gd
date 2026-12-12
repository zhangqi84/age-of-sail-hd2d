# MOD08:DOS:EXPLORE:RULE:landing/menus，中文版39F54..3A06E。
# 入口确认前无随机；每次确认/重开重抽泉水。每条命令独立提交，父航行持有时钟。
class_name LandingFlow
extends RefCounted

## A2 海上 17 赠礼确认卡左侧的图标（ui:hd2d 下的切图键）。
const GIFT_BADGE: StringName = &"icon.status.food"

var dialog: WorldDialog
var ctx: FlowContext
var world: WorldService
var site: DiscoveryState
var friendship: int = 0
var spring: bool = false
## 本次登陆“搜索”已找到泉水（A2 海上 19：菜单标题改“泉水”、多出“补水”指令）；每次登陆从头算。
var spring_found: bool = false
var water_kind: int = -1
var site_id: int = -1


func _init(context: FlowContext, owner: WorldService, identifier: int, water: int) -> void:
	ctx = context
	world = owner
	site = world.discovery(identifier)
	site_id = identifier
	water_kind = water
	dialog = WorldDialog.new(ctx, world)


func run(confirm_entry: bool = true) -> FlowResult:
	if water_kind < 0 or ctx.services.fleet == null:
		world.warn_once(&"world.landing_inputs_missing")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var village: bool = site != null and not site.excluded
	if confirm_entry:
		# 中文39F9D..39FB1：村落时439不等键接440，同一是否框。
		var entered: bool = false
		if village:
			var joined: Array = WorldText.village_landing()
			entered = await dialog.ask(439, joined, false, TextRef.ui("sea.land.ask"))
		else:
			entered = await dialog.ask(440, [], false, TextRef.ui("sea.land.ask_wild"))
		if not entered:
			if dialog.valid():
				ctx.state.voyage.current_landing_site_id = -1
				ctx.state.voyage.current_landing_water = -1
			site = null
			return dialog.result()
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	if hero == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	# #308 / 中文DS8246：进入前提交地点，菜单内保存也能保存本次真实选择。
	ctx.state.voyage.current_landing_site_id = site_id
	# NAV-20 / 中文DSB8DE：水域同时提交；原WORD在存档块外，现代档持久化，读档后重开菜单仍按它抽泉水。
	ctx.state.voyage.current_landing_water = water_kind
	spring = hero.luck * water_kind > ctx.rng.main.roll(100, &"world.landing.spring")
	friendship = 0
	spring_found = false
	ctx.state.voyage.landing_kind = 0
	return await menu(village)


func menu(village: bool) -> FlowResult:
	while dialog.valid():
		var commands: Array[StringName] = [&"search", &"gift", &"plunder", &"sail", &"wait"]
		if not village:
			commands.assign([&"sail", &"repair", &"search", &"wait"])
			if spring_found:
				commands.insert(3, &"water")
		var options: Array[MenuOption] = []
		for index: int in commands.size():
			options.append(
				MenuOption.make(index, TextRef.ui("world.landing.command", [commands[index]]))
			)
		SeaLandingCue.menu(ctx, village, friendship, spring_found)
		var choice: Choice = await dialog.choose(
			&"world.village" if village else &"world.land", options, false
		)
		if not dialog.valid():
			break
		if choice.leave_title:
			# RC-447：齿轮“返回标题画面”已确认。与海上返回标题同一出口 0x88，不走待机那一 tick
			# （不推进时钟、不跑日结与事件、不写档）；玩家的取消键仍然无效（下一行 continue）。
			return FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE, 0x88)
		if choice.cancelled or choice.value < 0 or choice.value >= commands.size():
			continue
		match commands[choice.value]:
			&"search":
				if village:
					await search()
				else:
					await LandingSupplyFlow.water(self)
			&"gift":
				await gift()
			&"plunder":
				await plunder()
			&"repair":
				await LandingSupplyFlow.repair(self)
			&"water":
				await LandingSupplyFlow.refill(self)
			&"sail":
				if await dialog.ask(417, [], false, TextRef.ui("sea.depart.ask")):
					ctx.state.voyage.anchored = false
					return dialog.result()
			&"wait":
				ctx.state.voyage.auto_navigation = false
				ctx.state.voyage.anchored = true
				ctx.state.voyage.landing_kind = 3 if village else (1 if water_kind >= 1 else 2)
				return dialog.result()
	return dialog.result()


## search中文版：食粮门在重复发现门之前，1和5同伤亡，无英文R16。
func search() -> void:
	var has_food: bool = false
	for ship: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, ship.ship_uid)
		if inventory != null and inventory.food != 0:
			has_food = true
	if not has_food:
		await dialog.show(428)
		return
	if site == null:
		return
	if site.discovered:
		await dialog.show(432)
		return
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	var definition: DiscoveryDef = ctx.data.discovery(site.id)
	if hero == null or definition == null:
		return
	if ExploreRules.search_score(hero.intuition, hero.luck, friendship) <= definition.difficulty:
		await dialog.show(429)
		return
	if definition.category in [1, 5]:
		if not await dialog.show(430, [WorldText.category(definition.category)]):
			return
		await casualties()
	else:
		if definition.category == 0:
			# 中文39B66/39C0B：类别0发现音先于结果文字。
			AudioCues.sfx(ctx, 7)
			ctx.events.emit(
				&"world.discovery_chest", {"id": site.id, "picture_id": definition.picture_id}
			)
		await dialog.show(431, [WorldText.category(definition.category)])
	if dialog.valid():
		world.mark_discovered(site.id)
		ctx.events.emit(
			&"world.discovery_card", {"id": site.id, "picture_id": definition.picture_id}
		)
		# RC-122 / 中文39C90..39C9F：置已发现位后调399A0弹发现物卡并等键，三条命中路径都走到这里。
		await ctx.ui.choose(WorldText.discovery_card(ctx, site.id, &"world.discovery_card"))


## crew-arithmetic：低16位有符号乘除，健康不变；即便损失0仍显示427。
func casualties() -> void:
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	if hero == null:
		return
	var percent: int = ExploreRules.casualty_percent(hero.swordplay, hero.battle_level)
	var total: int = 0
	for ship: FleetShip in SupplyRules.active(ctx.state):
		var value: int = SeaEventRules.crew_after(ship.crew, percent)
		total = IntOps.u16(total + ship.crew - value)
		ctx.services.fleet.set_casualty_crew(ship.ship_uid, value)
	await dialog.show(427, [total])


## gift：不跨船凑数，signed16食粮>=20的首船扣20；友好度WORD回绕。
## RC-280 / DEC-MODERNIZE：确认框原句下另起一行写耗粮（按顶栏换算），不写友好度等隐藏变化。
func gift() -> void:
	var cost: int = ExploreRules.GIFT_FOOD
	var question: TextRef = TextRef.ui(
		"world.gift_confirm", [TextRef.ui("world.confirm", [433]), SupplyRules.shown(cost)]
	)
	# A2 海上 17：卡左放食物图标，不放人物；卡上是带消耗的一句问句。
	var card: ConfirmCardSpec = ConfirmCardSpec.question(
		TextRef.ui("sea.gift.ask", [SupplyRules.shown(cost)]), GIFT_BADGE
	)
	if not await dialog.confirm_text(433, question, card):
		return
	for ship: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, ship.ship_uid)
		if inventory != null and IntOps.s16(inventory.food) >= cost:
			ctx.services.fleet.apply_world_inventory(ship.ship_uid, {"food": inventory.food - cost})
			friendship = IntOps.u16(friendship + 5)
			await dialog.show(434, [friendship])
			return
	await dialog.show(435)


## plunder：R5→437→R4→可选438/伤亡；随后品德和共享资源分配。
func plunder() -> void:
	if not await dialog.ask(436, [], true):
		return
	var food: int = (ctx.rng.main.roll(5, &"world.plunder.food") + 2) * 10
	if not await dialog.show(437, [food]):
		return
	if ctx.rng.main.roll(4, &"world.plunder.casualties") == 0:
		if not await dialog.show(438):
			return
		await casualties()
	if not dialog.valid():
		return
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	ctx.services.fleet.apply_world_person(
		hero.id,
		{"charm": ExploreRules.plunder_charm(hero.charm), "luck": hero.luck - mini(2, hero.luck)}
	)
	friendship = 0
	var pool: ShipCargoPool = ShipCargoPool.new()
	pool.items.append(ShipCargoAmount.new(&"food", -1, food))
	await WorldCargoFlow.run(dialog, pool)
