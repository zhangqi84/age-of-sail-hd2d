# gdlint: disable=max-public-methods
# K10领域入口统一跨模块查询/流程，日内天气和午夜疾病是不同调用点。
class_name WorldService
extends RefCounted
const StoryOrder = preload("res://core/rules/world/story_fleet_order.gd")
## EN C1F6..C206：海上逻辑视窗边长（sea_origin 起的方形区域）；视图按此取可见区。
const SEA_VIEW_CELLS: int = 24
## 中文 0..22 地图选格框边长（AutoPilotFlow、SeaLandingFlow 的选项范围）。
const MAP_PICK_CELLS: int = 23
## voyage.anomaly 的暴风取值（与 initialize_sea_view、AudioCues 同一口径）。
const ANOMALY_STORM: int = 1
## voyage.anomaly → 海上天气（画面选海面、雾与特效用）：0 无异常、1 暴风、2 无风、3 雾。
const SEA_WEATHER: Dictionary = {0: &"clear", 1: &"storm", 2: &"calm", 3: &"fog"}
## fleet_look 的 affiliation：属某国、海盗、无主或查不到国家。
const LOOK_NATION: StringName = &"nation"
const LOOK_PIRATE: StringName = &"pirate"
const LOOK_NONE: StringName = &"none"
## fleet_look 没有旗舰（舰队不存在或没有在役船）时的 ship_type，与 nation 无国家时的取值。
const LOOK_NO_SHIP: int = -1
const LOOK_NO_NATION: int = -1

var state: GameState
var data: GameData
var events: EventBus
var cat_cached: bool = false
var telescope_cached: bool = false
var lookout_radius: int = 0
var sea_origin: Vector2i = Vector2i(-1, -1)
var weather_sample: Vector2i = Vector2i(-1, -1)
var npc_graph: NpcGraph
var fleet_writer: FleetService
var economy_writer: EconomyService
# 中文3929E的DS:BDB8；仅会话上下文，-1表示未核默认值而非原版默认。
var last_dispatch_nation: int = -1
# 中文DS:C2EA舰队调度游标（不在存档块内）。移动扫描2021E..20390逐槽写入、日调度20529/20582
# 写候选槽；战后1617E→D71F→BD30→BCAE窗口扫描等未建模写者之后置-1（未知）。
var dispatch_slot: int = -1
var _last_position: Vector2i = Vector2i(-1, -1)
var _warned: Dictionary[StringName, bool] = {}


func _init(game_state: GameState, game_data: GameData, event_bus: EventBus) -> void:
	state = game_state
	data = game_data
	events = event_bus
	npc_graph = data.npc_graph()
	cache_departure_items()
	refresh_lookout()


## #145 中文2EC4C；海上261CD与海战1091B共用，不消耗行动或推进时间。
func run_items(ctx: FlowContext) -> FlowResult:
	return await ItemUseFlow.run(ctx, self)


func run_sea_step(ctx: FlowContext) -> FlowResult:
	return await NpcFlow.near(ctx, self)


func npc_day_slot(ctx: FlowContext) -> FlowResult:
	if ctx.services.calendar == null:
		return FlowResult.make()
	return await NpcFlow.daily(ctx, self, state.fleet(ctx.services.calendar.strategic_fleet_uid()))


## #250 中文D1仅取LOW8舰队槽；原生业务经K10 writer，不从剧情层直接写字段。
## RC-200 D1 补测（现代化改动 DEC-MODERNIZE）：玩家主动开战（MENU28 战斗、交涉开战）不写
## C2EA，原版此时游标是扫描结束值 70，38A4E 越界读 75..76，行为未定义；现代游标为 -1，
## 战前剧情 D1 会诊断取消、章节停住（若昂 5.5、卡塔琳娜 7.6、阿尔 2.2）。游标未知时按
## 敌方主动开战的同一口径取对手舰队槽，战后复位。返回是否由本函数设置。
func assume_dispatch_slot(slot: int) -> bool:
	if dispatch_slot >= 0 or slot < 0:
		return false
	dispatch_slot = slot
	return true


func release_dispatch_slot(slot: int, assumed: bool) -> void:
	if assumed and dispatch_slot == slot:
		dispatch_slot = -1


func retarget_story_fleet(slot: int) -> bool:
	var selected: Fleet = null
	for fleet: Fleet in state.fleets:
		if fleet.slot == IntOps.u8(slot):
			selected = fleet
			break
	if selected == null:
		Diagnostics.warn(&"story.fleet_order_source_missing", {"slot": IntOps.u8(slot)})
		return false
	var diagnostic: StringName = StoryOrder.apply(state, data, selected, dispatch_slot)
	if not diagnostic.is_empty():
		# 每次实际失败保留证据；warn_once会使后续真实尝试只剩旧历史。
		Diagnostics.warn(diagnostic, {"slot": selected.slot})
		return false
	return true


func list_npc_fleets_near(pos: Vector2i, radius: int) -> Array[Fleet]:
	var result: Array[Fleet] = []
	for fleet: Fleet in NpcRules.ordered(state):
		var delta: Vector2i = NpcRules.position(fleet) - pos
		if (
			fleet != state.player_fleet()
			and fleet.status_condition_0
			and maxi(absi(delta.x), absi(delta.y)) <= radius
		):
			result.append(fleet)
	return result


## #123 EN C1F6..C206；中文绘制入口待绑定。仅只读可见列表，不替代近距事件查询。
func list_visible_fleets() -> Array[Fleet]:
	var result: Array[Fleet] = []
	var player: Fleet = state.player_fleet()
	if player == null or state.voyage.anomaly in [1, 3] or sea_origin.x < 0:
		return result
	var view: Rect2i = Rect2i(sea_origin, Vector2i(SEA_VIEW_CELLS, SEA_VIEW_CELLS))
	var radius: int = maxi(2, lookout_radius)
	for fleet: Fleet in list_npc_fleets_near(NpcRules.position(player), radius):
		if view.has_point(NpcRules.position(fleet)):
			result.append(fleet)
	return result


## 画面地形标记由领域识别，不让game复制港口tile范围。
func get_sea_cell_kind(position: Vector2i) -> int:
	var map: WorldMapDef = data.world_map()
	if map == null:
		return -1
	var tile: int = map.tile(position)
	if tile >= 0x74 and tile <= 0x7b:
		return 2
	return 0 if tile < 0x34 else 1


## 只读：当前是否暴风（画面换暴风光照与特效用；规则选表仍由 get_palette_selection 决定）。
func is_storm() -> bool:
	return state.voyage.anomaly == ANOMALY_STORM


## 只读：海上天气 clear / storm / calm / fog（见 SEA_WEATHER）；未知值按 clear。
func sea_weather() -> StringName:
	return SEA_WEATHER.get(state.voyage.anomaly, &"clear")


## 只读：舰队外观（画面画旗舰船型与国别旗色用），玩家与 NPC 舰队同一接口。不改状态、不取随机数。
## 返回 {"ship_type": int, "nation": int, "affiliation": StringName}：
## - ship_type：旗舰船型；玩家取主角任船长的在役船，NPC 取槽号最小的在役船；都没有时 LOOK_NO_SHIP。
## - affiliation：LOOK_NATION（nation 为国家编号）、LOOK_PIRATE 或 LOOK_NONE（nation 均为 LOOK_NO_NATION）。
##   玩家按主角国籍；NPC 原版编组槽按槽号十位（与 BattleFleetRoles.nation 同口径），其他槽按提督国籍。
func fleet_look(fleet_uid: int) -> Dictionary:
	var fleet: Fleet = state.fleet(fleet_uid)
	var result: Dictionary = {
		"ship_type": LOOK_NO_SHIP, "nation": LOOK_NO_NATION, "affiliation": LOOK_NONE
	}
	if fleet == null:
		return result
	var is_player: bool = fleet == state.player_fleet()
	var flagship: Ship = _look_flagship(fleet, is_player)
	if flagship != null:
		result["ship_type"] = flagship.type_id
	var nation: int = LOOK_NO_NATION
	if is_player or not BattleFleetRoles.original(fleet.slot):
		var person: Person = state.person(state.player.hero_id if is_player else fleet.admiral_id)
		if person != null:
			nation = person.nation_id
	else:
		nation = BattleFleetRoles.nation(fleet.slot)
	if nation == NationDomain.PIRATES:
		result["affiliation"] = LOOK_PIRATE
	elif nation >= 0 and NationDomain.nation(state, nation) != null:
		result["affiliation"] = LOOK_NATION
		result["nation"] = nation
	return result


func _look_flagship(fleet: Fleet, is_player: bool) -> Ship:
	return InformationProjection.flagship(state, fleet, is_player)


## CH 1E96E..1E9B3；只读场景选表。invert显式表示C2D6，不猜SessionSettings位。
func get_palette_selection(invert: bool = false) -> Vector2i:
	return ScenePaletteRules.select(
		state.calendar.tick, state.world.current_port_id == -1, state.voyage.anomaly, invert
	)


## MOD08 rats-scurvy，中文物品25（MAIN 4578C名表）与原版猫对应。
## K13采用存档时重建派生缓存；航行期间保持出港值，不能每日重新扫描。
func cache_departure_items() -> void:
	var cat_id: int = data.id_of(&"original:item:25")
	cat_cached = cat_id >= 0 and state.party.item_ids.has(cat_id)
	# carry-id-flags / sea-setup D8DA..D903：只有24，第二条Telescope27不生效。
	var telescope_id: int = data.id_of(&"original:item:24")
	telescope_cached = telescope_id >= 0 and state.party.item_ids.has(telescope_id)


func refresh_lookout() -> void:
	lookout_radius = SeaViewRules.lookout_range(state, telescope_cached)


## K13显式出港/采用存档后初始化；普通航行不能每步强制居中。
func initialize_sea_view() -> void:
	# 中文0D71F/0D886：整幅海上画面重建才续播，普通跟随不重复触发。
	if is_storm():
		AudioCues.sfx_for_state(state, events, 4)
	var fleet: Fleet = state.player_fleet()
	if fleet != null:
		_last_position = Vector2i(fleet.world_x, fleet.world_y)
		sea_origin = SeaViewRules.initialize(_last_position)
		_store_sea_origin()
		ChartRules.reveal(state.world, _last_position)


## MOD08 day-loop EN205CA：INC→追赶→G0且海上→重绘→事件/瞭望。
func run_after_step(ctx: FlowContext) -> FlowResult:
	if state.world.current_port_id != -1 or state.player_fleet() == null:
		return FlowResult.make()
	update_sea_view()
	var result: FlowResult = await SeaEventFlow.run(ctx, self)
	if result.kind != FlowResult.Kind.OK:
		return result
	if result.data.get("event_consumed", false):
		refresh_lookout()
		return result
	return await LookoutFlow.run(ctx, self, Rect2i(sea_origin, Vector2i(24, 24)), lookout_radius)


func update_sea_view() -> void:
	var fleet: Fleet = state.player_fleet()
	var pos: Vector2i = Vector2i(fleet.world_x, fleet.world_y)
	if sea_origin.x < 0:
		# 正常新游戏已初始化、SaveEntryFlow已恢复；直接重建服务但未调用两者时才兜底。
		warn_once(&"world.saved_sea_origin_unwired")
		initialize_sea_view()
	elif IntOps.div_trunc(pos.x, 720) != IntOps.div_trunc(_last_position.x, 720):
		# sailing-core 4489C3..448A23：成功换区按24格对齐，之后才普通跟随。
		sea_origin.x = IntOps.div_trunc(pos.x, 24) * 24
	if absi(pos.y - _last_position.y) > 540:
		sea_origin.y = IntOps.div_trunc(pos.y, 24) * 24
	sea_origin = SeaViewRules.follow(sea_origin, pos, state.settings.scroll_range)
	# EN chart-view-1/2：72窗索引未变时跳过整个揭图循环。
	if NpcRules.window(pos) != NpcRules.window(_last_position):
		ChartRules.reveal(state.world, pos)
	_last_position = pos
	_store_sea_origin()
	events.emit(&"world.sea_view", {"origin": sea_origin})


func run_landing(ctx: FlowContext, site_id: int, water_kind: int = 1) -> FlowResult:
	return await LandingFlow.new(ctx, self, site_id, water_kind).run()


## wind-update EN1F282：只更新规则状态；UI和损伤阶段由run_weather保持原顺序。
func weather_day(rng: GameRng) -> void:
	var fleet: Fleet = state.player_fleet()
	weather_sample = Vector2i(-1, -1)
	if fleet == null:
		warn_once(&"world.weather_player_fleet_missing")
		return
	weather_sample = data.weather_region(
		Vector2i(fleet.world_x, fleet.world_y), state.calendar.month
	)
	if weather_sample.x < 0:
		return
	var control: VoyageControl = state.voyage
	if control.anomaly == 0:
		var varied: int = WeatherRules.varied_wind(weather_sample.x, rng)
		control.wind_speed = varied & 7
		control.wind_direction = (varied >> 3) & 7
		control.wind_region = 0
	else:
		control.wind_region = (weather_sample.x >> 6) & 3
	control.current_speed = weather_sample.y & 7
	control.current_direction = (weather_sample.y >> 3) & 7
	control.current_weather_region = (weather_sample.y >> 6) & 3


func run_weather(ctx: FlowContext) -> FlowResult:
	var result: FlowResult = await WorldWeatherFlow.run(ctx, self)
	if result.kind == FlowResult.Kind.OK:
		refresh_lookout()
	return result


## MOD08探索与其他模块统一使用此入口；每类名声上限50000。
func add_fame(kind: StringName, delta: int, source: StringName) -> void:
	if kind not in [&"trade", &"piracy", &"adventure"]:
		warn_once(&"world.fame_kind_invalid")
		return
	for fame: HeroFame in state.hero_fame:
		if fame.id == state.player.hero_id:
			var old: int = fame.get(kind)
			var value: int = clampi(old + delta, 0, 50000)
			fame.set(kind, value)
			emit_fame(kind, old, value, source)
			return
	warn_once(&"world.hero_fame_missing")


## 通知卡片（11-03）：名声增减与爵位升降统一从这里发；值没变不发。
func emit_fame(kind: StringName, old: int, value: int, source: StringName) -> void:
	FameEvents.emit(events, kind, old, value, source)


func discovery(identifier: int) -> DiscoveryState:
	for site: DiscoveryState in state.discoveries:
		if site.id == identifier:
			return site
	return null


func mark_discovered(discovery_id: int) -> void:
	var site: DiscoveryState = discovery(discovery_id)
	if site != null:
		site.discovered = true
		var definition: DiscoveryDef = data.discovery(discovery_id) if data != null else null
		var picture: StringName = definition.picture_id if definition != null else &""
		events.emit(&"world.discovered", {"id": discovery_id, "picture_id": picture})


## UI后必须验证整个服务所有权；不能向刚读入的状态补写旧流程后半段。
func show(ctx: FlowContext, key: String, args: Array = []) -> FlowResult:
	var services: Services = ctx.services
	var clock: Calendar = ctx.state.calendar
	var calendar: CalendarService = ctx.services.calendar
	await ctx.ui.show_text(TextRef.ui(key, args))
	if not owns(ctx, services, clock, calendar):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make()


## MOD08 weather-lifecycle/cures：使用物品的扣除由菜单负责，此入口只处理效果。
## 香油即使无暴风也取R6；毒药与柠檬汁只清对应疾病位。
func apply_cure(kind: StringName, rng: GameRng) -> bool:
	match kind:
		&"balm":
			if state.voyage.anomaly == 1:
				state.voyage.anomaly = 0
			state.voyage.balm_days = rng.roll(6, &"world.balm.days") + 10
		&"rat_poison":
			state.voyage.rats = false
		&"lime_juice":
			state.voyage.scurvy = false
		_:
			return false
	return true


## 食水已由K09结算；新flag显示后立即施效，先鼠后病且不能把两次发生抽签合并。
func run_daily_disease(ctx: FlowContext) -> FlowResult:
	if state.world.current_port_id != -1:
		return FlowResult.make()
	var hero: Person = state.person(state.player.hero_id)
	if hero == null or ctx.services.fleet == null:
		warn_once(&"world.disease_owner_missing")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var owner_services: Services = ctx.services
	var clock: Calendar = state.calendar
	var calendar: CalendarService = ctx.services.calendar
	if WeatherRules.new_rats(
		state.party.days_at_sea,
		state.voyage.rats,
		cat_cached,
		hero.nav_level,
		hero.luck,
		ctx.rng.main
	):
		# 契约 29（portrait-callsites.md 1E5B6）：参谋（副官优先）报鼠患，1E5CA 关窗。
		DialogPortrait.show_advisor(ctx)
		await ctx.ui.show_text(TextRef.ui("world.rats", [473]))
		DialogPortrait.close(ctx)
		if not owns(ctx, owner_services, clock, calendar):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		state.voyage.rats = true
	if state.voyage.rats:
		ctx.services.fleet.apply_disease(&"rats", ctx.rng.main)
	if WeatherRules.new_scurvy(
		state.party.days_at_sea, state.voyage.scurvy, hero.luck, ctx.rng.main
	):
		# 契约 29（1E67C）：参谋（副官优先）报坏血病，1E690 关窗。
		DialogPortrait.show_advisor(ctx)
		await ctx.ui.show_text(TextRef.ui("world.scurvy", [474]))
		DialogPortrait.close(ctx)
		if not owns(ctx, owner_services, clock, calendar):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		state.voyage.scurvy = true
	if state.voyage.scurvy:
		ctx.services.fleet.apply_disease(&"scurvy", ctx.rng.main)
	refresh_lookout()
	return FlowResult.make()


## MOD08 midnight：每日先清天气公告80及整个daily字节，40预告仍保留。
func clear_daily_flags(ctx: FlowContext) -> FlowResult:
	state.voyage.announced = false
	if ctx.services.economy != null:
		ctx.services.economy.clear_daily_flags()
	else:
		warn_once(&"world.daily_economy_unwired")
	state.daily.action_condition_128 = false
	return FlowResult.make()


## MOD08 midnight/cures：日结末尾消耗既有香油保护，不随机重设。
func balm_daily(_ctx: FlowContext) -> FlowResult:
	state.voyage.balm_days -= mini(state.voyage.balm_days, 1)
	return FlowResult.make()


func owns(ctx: FlowContext, services: Services, clock: Calendar, calendar: CalendarService) -> bool:
	return (
		ctx.state == state
		and ctx.services == services
		and ctx.services.world == self
		and state.calendar == clock
		and ctx.services.calendar == calendar
	)


func warn_once(code: StringName) -> void:
	if not _warned.has(code):
		_warned[code] = true
		Diagnostics.warn(code)


## #67 comment6205942085：SNR1:2AC8同一可写名字，旧档缺省空；K15显示优先custom。
func rename_supply_port(port_id: int, value: String) -> bool:
	if value.is_empty() or value.length() > 8:
		return false
	for character: String in value:
		var code: int = character.unicode_at(0)
		if code < 32 or (code >= 127 and code <= 159):
			return false
	for location: PortLocation in state.port_locations:
		if location.id == port_id:
			location.custom_name = value
			events.emit(&"world.port_renamed", {"port_id": port_id})
			return true
	return false


## 无Services反向持有，避免RefCounted循环；加载新状态时整套服务重新装配。
func bind_domain_writers(fleet_service: FleetService, economy_service: EconomyService) -> void:
	fleet_writer = fleet_service
	economy_writer = economy_service
	if economy_writer != null:
		economy_writer.bind_investment_writer(self)


## #119 投资港口控制权及名声写回由K10拥有；K08保留扣款顺序。
func commit_investment(port_id: int, controller: int) -> bool:
	return InvestmentWorldCommit.apply(state, events, port_id, controller)


func domain_context() -> FlowContext:
	var services: Services = Services.new()
	services.world = self
	services.fleet = fleet_writer
	services.economy = economy_writer
	return FlowContext.new(state, data, null, events, services)


## 中文MONTH-NATION子链；周期表展开调用各步骤，不再调用本聚合入口两次。
func nation_month(rng: GameRng) -> void:
	if fleet_writer == null or economy_writer == null:
		warn_once(&"world.nation_writers_missing")
		return
	var ctx: FlowContext = domain_context()
	NationProfit.update(state, data)
	NationPlan.update(state, data, rng)
	NationDiplomacy.run(ctx, self, rng)
	for family: int in 3:
		NationRebuild.run(ctx, family, rng)
	NationRelaunch.run(ctx, rng)
	aid_monthly(ctx)


func get_port_owner(port_id: int) -> int:
	var location: PortLocation = NationDomain.location(state, port_id)
	return location.nation_id if location != null else -1


## 中文1E816..1E8FA：归属变更后，外洋低商业港置bit08；其余地理位不动。
func set_port_owner(port_id: int, nation: int, cause: StringName) -> void:
	var location: PortLocation = NationDomain.location(state, port_id)
	if location == null or nation < 0 or nation > NationDomain.PIRATES:
		warn_once(&"world.port_owner_invalid")
		return
	if location.nation_id == nation:
		return
	var previous: int = location.nation_id
	location.nation_id = nation
	var port: PortState = state.port(port_id)
	if port != null and NationDomain.ordinal(data, port_id) > 41 and port.commerce < 150:
		location.selected = true
	events.emit(
		&"world.port_owner_changed",
		{
			"port": port_id,
			"nation": nation,
			"previous": previous,
			"ally": nation == NationDomain.hero_nation(state),
			"cause": cause
		}
	)


func get_relation(a: int, b: int) -> int:
	return BattleWorldCommit.relation(state, a, b)


## #76批准6207376700：新入口只提交战斗算值，不扩大月度/投资逻辑。
func commit_battle_relation(a: int, b: int, value: int) -> bool:
	return BattleWorldCommit.set_relation(state, a, b, value)


func commit_battle_friendliness(nation: int, value: int) -> bool:
	return BattleWorldCommit.set_friendliness(state, nation, value)


## #321 中文1BB90：新游戏把日志区全填FF。
func initialize_new_game_voyage_log() -> void:
	state.voyage_log.clear()


## #321 中文23485：按当前日历追加一条航海日志；满48条丢最旧。各WORD按原宽度截断。
func append_voyage_log(
	kind: int, subject: int, detail: int = 0, price_low: int = 0, quantity: int = 0
) -> void:
	var entry: VoyageLogEntry = VoyageLogEntry.new()
	entry.date_code = VoyageLogRules.date_code(state.calendar)
	entry.kind = IntOps.u16(kind)
	entry.subject = IntOps.u16(subject)
	entry.detail = IntOps.u16(detail)
	entry.price_low = IntOps.u16(price_low)
	entry.quantity = IntOps.u16(quantity)
	VoyageLogRules.append(state.voyage_log, entry)
	events.emit(&"world.voyage_logged", entry.to_dict())


## #318：主角对某国的友好度（HeroFame.relations）；越界返回-1并诊断。
func get_hero_relation(nation: int) -> int:
	var fame: HeroFame = BattleWorldCommit.fame(state)
	if fame == null or nation < 0 or nation >= fame.relations.size():
		BattleWorldCommit.reject()
		return -1
	return fame.relations[nation]


## #318 中文20881/2FC14：敌对入港事件的友好度写回，沿用0..200有界提交。
func commit_hero_relation(nation: int, value: int) -> bool:
	return BattleWorldCommit.set_friendliness(state, nation, value)


func commit_battle_fame(values: Dictionary, source: StringName = &"combat") -> bool:
	var fame: HeroFame = BattleWorldCommit.fame(state)
	var before: Dictionary = FameEvents.snapshot(fame)
	var ok: bool = BattleWorldCommit.set_fame(state, values)
	FameEvents.emit_changes(events, fame, before, source)
	return ok


func commit_battle_fleet(fleet_uid: int, values: Dictionary) -> bool:
	if values.has("goods_id"):
		var identifier: Variant = values["goods_id"]
		if not identifier is int:
			return BattleWorldCommit.reject()
		var goods_id: int = identifier
		if goods_id != -1 and not data.has_id(&"goods", goods_id):
			return BattleWorldCommit.reject()
	return BattleWorldCommit.fleet(state, fleet_uid, values)


## #76批准6207853101：K12判断投降后继，仅复用K10既有回母港动作。
func send_battle_fleet_home(fleet_uid: int) -> bool:
	var owner: Fleet = state.fleet(fleet_uid)
	if owner == null:
		return BattleWorldCommit.reject()
	NpcMissionRules.home(state, data, owner)
	return true


func get_national_info(nation: int) -> NationalInfo:
	return NationalInfo.read(state, nation)


func nation_profit_monthly(_ctx: FlowContext) -> FlowResult:
	NationProfit.update(state, data)
	return FlowResult.make()


func nation_strategy_monthly(ctx: FlowContext) -> FlowResult:
	NationPlan.update(state, data, ctx.rng.main)
	return FlowResult.make()


func relations_monthly(ctx: FlowContext) -> FlowResult:
	NationDiplomacy.run(ctx, self)
	return FlowResult.make()


func aid_monthly(_ctx: FlowContext) -> FlowResult:
	var fame: HeroFame = BattleWorldCommit.fame(state)
	if fame == null:
		warn_once(&"world.aid_fame_missing")
		return FlowResult.make()
	for identifier: int in range(NationDomain.KINGDOMS):
		var nation: NationState = BattleWorldCommit.nation(state, identifier)
		if nation == null:
			continue
		var value: Vector4i = NationMath.aid(
			fame.relations[identifier],
			fame.rank,
			nation.guild_profit,
			Vector4i(
				nation.gold_aid_thousands,
				nation.aid_accumulator,
				nation.aid_ship_type_id,
				nation.aid_ship_count
			)
		)
		nation.gold_aid_thousands = value.x
		nation.aid_accumulator = value.y
		nation.aid_ship_type_id = value.z
		nation.aid_ship_count = value.w
	return FlowResult.make()


func ports_daily(ctx: FlowContext) -> FlowResult:
	return NationCalendarFlow.daily(ctx, self)


func ports_monthly(ctx: FlowContext) -> FlowResult:
	return NationCalendarFlow.monthly(ctx, self)


func bank_monthly(ctx: FlowContext) -> FlowResult:
	if ctx.services.economy == null:
		warn_once(&"world.bank_economy_missing")
	else:
		var encoded: Vector2i = NationCalendarRules.bank(
			state.player.bank_hundreds, state.player.bank_remainder
		)
		ctx.services.economy.apply_world_bank(encoded.x, encoded.y)
	return FlowResult.make()


func season_items_monthly(ctx: FlowContext) -> FlowResult:
	if state.calendar.month % 6 != 2:
		return FlowResult.make()
	# GameData已保存两季完整表，weather_region依下月取表；无需复制活动DOS缓冲。
	# 此步骤仍在旧月份下清许可证，后续日历推进后查询自动换季。
	if ctx.services.economy == null:
		warn_once(&"world.season_economy_missing")
	else:
		ctx.services.economy.expire_world_permits()
	return FlowResult.make()


func special_ports_daily(ctx: FlowContext) -> FlowResult:
	if ctx.services.economy == null:
		warn_once(&"world.special_ports_economy_missing")
	else:
		ctx.services.economy.advance_world_investigations()
	return FlowResult.make()


func merchant_rebuild_monthly(ctx: FlowContext) -> FlowResult:
	NationRebuild.run(ctx, 0, ctx.rng.main)
	return FlowResult.make()


func convoy_rebuild_monthly(ctx: FlowContext) -> FlowResult:
	NationRebuild.run(ctx, 1, ctx.rng.main)
	return FlowResult.make()


func voyager_rebuild_monthly(ctx: FlowContext) -> FlowResult:
	NationRebuild.run(ctx, 2, ctx.rng.main)
	return FlowResult.make()


func commander_activate_monthly(ctx: FlowContext) -> FlowResult:
	NationRelaunch.run(ctx, ctx.rng.main)
	return FlowResult.make()


func free_personnel_monthly(ctx: FlowContext) -> FlowResult:
	NationPersonnel.monthly(ctx, ctx.rng.main)
	return FlowResult.make()


func ships_monthly(ctx: FlowContext) -> FlowResult:
	NationRivals.ships(ctx, ctx.rng.main)
	return FlowResult.make()


func rival_growth_monthly(ctx: FlowContext) -> FlowResult:
	NationGrowth.run(ctx, ctx.rng.main)
	return FlowResult.make()


## 中文2DE48：K08请求，K10仅提交休息位，K13后续消费时间。
func request_lodge_rest() -> void:
	state.daily.action_condition_128 = true


## 中文2F7F6/2F913：首都决定当前宫廷国家，非主角当前国籍。
func palace_nation(port_id: int) -> NationState:
	for nation: NationState in state.nations:
		if nation.id < NationDomain.KINGDOMS and nation.capital_port_id == port_id:
			return nation
	return null


## 中文2F96F：只在已确认显示后清资助，不改变累计/赠船次数。
func consume_palace_gold(nation_id: int, expected: int) -> bool:
	var nation: NationState = BattleWorldCommit.nation(state, nation_id)
	if nation == null or expected <= 0 or nation.gold_aid_thousands != expected:
		return false
	nation.gold_aid_thousands = 0
	return true


## 中文2FA41：订单预留后扣次数，命名取消不恢复。
func consume_palace_ship(nation_id: int) -> bool:
	var nation: NationState = BattleWorldCommit.nation(state, nation_id)
	if nation == null or nation.aid_ship_count <= 0:
		return false
	nation.aid_ship_count -= 1
	return true


## 中文2F8B5..2F8FA：逐步提交；保留身份高位、爵位与+8赠船次数。
func palace_defect(port_id: int) -> bool:
	var nation: NationState = palace_nation(port_id)
	var hero: Person = state.person(state.player.hero_id)
	var fame: HeroFame = BattleWorldCommit.fame(state)
	var fleet: Fleet = state.player_fleet()
	if nation == null or hero == null or fame == null or fleet == null or fleet_writer == null:
		return false
	var old_nation: int = hero.nation_id
	if not fleet_writer.commit_world_person(hero.id, {"nation_id": nation.id}):
		return false
	fleet.home_port_id = port_id
	if nation.target_nation == 7:
		nation.target_nation = 6
	nation.gold_aid_thousands = 0
	nation.aid_accumulator = 0
	nation.aid_ship_type_id = -1
	if old_nation < fame.relations.size() and fame.relations[old_nation] >= 30:
		fame.relations[old_nation] -= 30
	fame.relations[nation.id] = maxi(
		HostileEntryRules.JOIN_RELATION, mini(200, fame.relations[nation.id] + 10)
	)
	return true


## #106 中文1BB58，只有舰队+29的bit0。
func initialize_player_fleet_status() -> void:
	var fleet: Fleet = state.player_fleet()
	if fleet != null:
		fleet.status_condition_0 = true


## #106 中文1BB7C，位置表+15 OR50，不是经济港口表。
func mark_new_game_port(port_id: int) -> void:
	var port: PortLocation = NationDomain.location(state, port_id)
	if port != null:
		port.known = true
		port.visited = true


## #106 中文1BA54：复用已核的98域/50去除/10宝图初始化。
func initialize_new_game_discoveries(ctx: FlowContext) -> bool:
	return ExplorationInit.run(ctx, self)


## #106 中文1BAEA；此时不揭图，图表必须等第9步。
func initialize_new_game_origin() -> void:
	var fleet: Fleet = state.player_fleet()
	if fleet != null:
		_last_position = Vector2i(fleet.world_x, fleet.world_y)
		sea_origin = SeaViewRules.initialize(_last_position)
		_store_sea_origin()


## #106 中文1B9BD→282CA：清540字节，再置130格；节点只OR，非全清。
func initialize_new_game_chart() -> void:
	state.world.charted_cells.fill(false)
	ChartRules.initialize(state.world)
	refresh_charted_nodes()


## 中文 2fd9:333A（文件 282CA）：按已揭海图格重算航路节点的“已探明”位（DS:1046），只 OR 不清。
## 节点格 = ((x & 7FFFh) ÷ 24, signed(y) ÷ 24)，查 DS:DE8 每行 12 字节的海图位。原版三处调用：
## 新游戏 1BA12、入港 20FF1、进入海上航行例程 39ED7（2fd9:14F3C 入口）。委任寻路只走已探明节点（RC-143/144）。
func refresh_charted_nodes() -> void:
	const ORIGINAL_CHART_NODES: int = 622
	if npc_graph == null:
		return
	for index: int in mini(ORIGINAL_CHART_NODES, npc_graph.nodes.size()):
		var pos: Vector2i = npc_graph.position(index)
		var x: int = IntOps.div_trunc(pos.x & 0x7fff, 24)
		var y: int = IntOps.div_trunc(IntOps.s16(pos.y), 24)
		var cell: int = y * 96 + x
		if cell >= 0 and cell < state.world.charted_cells.size():
			if state.world.charted_cells[cell] and index < state.world.charted_nodes.size():
				state.world.charted_nodes[index] = true


## #107批准6219893975：采用保存原点不揭图；旧档缺省只重建镜头并诊断一次。
func restore_saved_sea_origin() -> void:
	var fleet: Fleet = state.player_fleet()
	if fleet == null:
		return
	_last_position = Vector2i(fleet.world_x, fleet.world_y)
	if state.world.saved_sea_x >= 0 and state.world.saved_sea_y >= 0:
		sea_origin = Vector2i(state.world.saved_sea_x, state.world.saved_sea_y)
	else:
		warn_once(&"world.legacy_sea_origin_rebuilt")
		sea_origin = SeaViewRules.initialize(_last_position)
		_store_sea_origin()


func _store_sea_origin() -> void:
	state.world.saved_sea_x = sea_origin.x
	state.world.saved_sea_y = sea_origin.y
