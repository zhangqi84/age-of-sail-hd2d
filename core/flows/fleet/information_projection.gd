# #143 中文 MAIN SHA5854c3fc…：213A3/21A39/21E11，服务层只读投影，不刷新缓存。
class_name InformationProjection
extends RefCounted

## 关系状态词“敌对”的原版色号（0x394 = ESC C2）。
const HOSTILE_INK: int = 2

# 中文 MAIN.EXE SHA5854c3fc…，21C99..21CB2：DS:082A通用爵位表，
# 原主角槽5用DS:0884；DS文件起点3D350，每项9字节。以稳定key识别原人物。
## 七个国名在 MAIN.EXE 里的偏移（人物情报窗 38A 句与旅馆人物卡共用）。
const NATION_NAMES: Array[int] = [0x3d58d, 0x3d594, 0x3d59b, 0x3d5a6, 0x3d5ab, 0x3d5b2, 0x3d5b7]
const SPECIAL_RANK_PERSON: StringName = InformationText.SPECIAL_RANK_PERSON
const RANK_TABLE_FILE: int = InformationText.RANK_TABLE_FILE
const SPECIAL_RANK_TABLE_FILE: int = InformationText.SPECIAL_RANK_TABLE_FILE
const RANK_ENTRY_BYTES: int = InformationText.RANK_ENTRY_BYTES
const ABILITIES: Array[StringName] = [
	&"leadership", &"seamanship", &"knowledge", &"intuition", &"courage", &"swordplay", &"charm"
]
const ABILITY_LABELS: Array[StringName] = [
	&"dos-zh:MAIN.EXE:byte:0003D5D9",
	&"dos-zh:MAIN.EXE:byte:0003D5E0",
	&"dos-zh:MAIN.EXE:byte:0003D5E7",
	&"dos-zh:MENU.DAT:byte:00000633",
	&"ui:information.courage",
	&"ui:information.swordplay",
	&"ui:information.charm"
]


static func ship(service: FleetService, uid: int) -> Dictionary:
	var state: GameState = service.state
	var vessel: Ship = state.ship(uid)
	var desc: FleetShip = service.descriptor(uid)
	var inv: ShipInventory = ShipRules.inventory(state, uid)
	if vessel == null or desc == null or inv == null or service.data == null:
		return {"valid": false}
	var kind: ShipTypeDef = service.data.ship_type(vessel.type_id)
	if kind == null:
		return {"valid": false}
	# AF36每个水粮各先/10，五货槽FF跳过；不采用可能过时的load_cache。
	var water: int = IntOps.div_trunc(IntOps.s16(inv.water), 10)
	var food: int = IntOps.div_trunc(IntOps.s16(inv.food), 10)
	var supplies: int = IntOps.u16(water + food + inv.materials + inv.ammunition)
	for index: int in mini(inv.cargo_goods_ids.size(), inv.cargo_amounts.size()):
		if inv.cargo_goods_ids[index] != -1:
			supplies = IntOps.u16(supplies + inv.cargo_amounts[index])
	var load_value: int = IntOps.u16(supplies + desc.crew + desc.cannons)
	var stats: Dictionary = {
		"water": water,
		"food": food,
		"materials": inv.materials,
		"ammunition": inv.ammunition,
		"supplies": supplies,
		"load": load_value
	}
	var fields: Array[Dictionary] = []
	# 中文213F7/21632：头部先以 DSA76B“%s级”显示该船型的模板船名（船记录 0x28+船型），再显示船名（FLEET-6）。
	if not kind.template_name_text_id.is_empty():
		fields.append(
			InformationText.row(
				&"type",
				InformationText.main(0x47abb, [TextRef.of(StringName(kind.template_name_text_id))])
			)
		)
	fields.append(
		InformationText.row(
			&"name", InformationText.message(0x374, [InformationText.ship_name(vessel)])
		)
	)
	var captain: Person = state.person(inv.captain_id)
	if captain != null:
		fields.append(
			InformationText.row(
				&"captain", InformationText.message(0x375, [InformationText.person_first(captain)])
			)
		)
	var current: Array[int] = [
		desc.durability, desc.rudder, desc.sails, desc.crew, inv.crew_health, supplies, load_value
	]
	var maximum: Array[int] = [
		desc.max_durability,
		kind.base_rudder,
		kind.base_sails,
		vessel.crew_capacity,
		100,
		vessel.cargo_capacity,
		kind.capacity
	]
	for index: int in InformationText.SHIP_LABELS.size():
		fields.append(
			InformationText.row(
				StringName("stat_%d" % index),
				InformationText.message(
					0x37f,
					[
						InformationText.menu(InformationText.SHIP_LABELS[index]),
						IntOps.s16(current[index]),
						IntOps.s16(maximum[index])
					]
				)
			)
		)
	var supplies_shown: Array[int] = [water, food, inv.materials, inv.ammunition]
	for index: int in supplies_shown.size():
		fields.append(
			InformationText.labeled(
				&"supply",
				InformationText.main(InformationText.SUPPLY_LABELS[index]),
				InformationText.main(0x47ab7, [IntOps.s16(supplies_shown[index])])
			)
		)
	var navigation: int = IntOps.div_trunc(IntOps.u16(desc.crew * inv.sailing_crew_percent), 100)
	var lookout: int = IntOps.div_trunc(IntOps.u16(desc.crew * inv.secondary_crew_percent), 100)
	# 中文216CC：分工人数 37A 前的 379“驾驶/瞭望/甲板”作同一行标签（RC-082）。
	fields.append(
		InformationText.labeled(
			&"crew_roles",
			InformationText.message(0x379),
			InformationText.message(
				0x37a, [navigation, lookout, IntOps.u16(desc.crew - navigation - lookout)]
			)
		)
	)
	fields.append(
		InformationText.row(&"minimum_crew", InformationText.message(0x37b, [kind.min_crew]))
	)
	var cannon_offsets: Array[int] = InformationText.CANNON_NAMES
	if desc.cannon_type >= 0 and desc.cannon_type < cannon_offsets.size():
		fields.append(
			InformationText.row(
				&"cannon_type",
				InformationText.message(
					0x377, [InformationText.main(cannon_offsets[desc.cannon_type])]
				)
			)
		)
		var weight: int = service.data.gun_cargo_weight(desc.cannon_type)
		if desc.cannon_type != 0 and weight >= 0:
			fields.append(
				InformationText.row(
					&"cannons",
					InformationText.message(
						0x378,
						[desc.cannons, vessel.cannon_capacity, IntOps.u16(desc.cannons * weight)]
					)
				)
			)
	var sailing: SailingShip = SummaryRules.project(state, service.data, desc)
	if sailing.valid():
		var stages: Dictionary = SpeedRules.panel_stages(sailing)
		var score: int = stages["score"]
		fields.append(
			InformationText.row(
				&"speed", InformationText.message(0x37e, [IntOps.div_trunc(score + 1, 2)])
			)
		)
	if kind.capacity > 0:
		# 37C“积载率  :”与百分比 37D 同一行（RC-082）。
		fields.append(
			InformationText.labeled(
				&"load_percent",
				InformationText.message(0x37c),
				InformationText.message(0x37d, [IntOps.div_trunc(100 * load_value, kind.capacity)])
			)
		)
	return {
		"valid": true,
		"ship_uid": uid,
		"picture": StringName("original:ship_type:%d:card" % vessel.type_id),
		"title": InformationText.message(0x374, [InformationText.ship_name(vessel)]),
		"fields": fields,
		"stats": stats
	}


## 人物情报窗国籍一栏的国名（MAIN.EXE 3D58D 起七个国名）；A3 旅馆人物卡的国籍纸签同用。越界返回 null。
static func nation_name(nation_id: int) -> TextRef:
	if nation_id < 0 or nation_id >= NATION_NAMES.size():
		return null
	return InformationText.main(NATION_NAMES[nation_id])


static func person(service: FleetService, id: int, own: bool) -> Dictionary:
	var value: Person = service.state.person(id)
	if value == null:
		return {"valid": false}
	var fields: Array[Dictionary] = []
	var abilities: Array[int] = []
	fields.append(InformationText.row(&"age", InformationText.message(0x382, [value.age])))
	for index: int in ABILITIES.size():
		var amount: int = value.get(ABILITIES[index])
		abilities.append(amount)
		fields.append(
			InformationText.row(
				ABILITIES[index],
				InformationText.main(0x47adc, [TextRef.of(ABILITY_LABELS[index]), amount])
			)
		)
	for part: Array in [
		[&"nav_level", 0x386], [&"nav_exp", 0x387], [&"battle_level", 0x388], [&"battle_exp", 0x389]
	]:
		var key: StringName = part[0]
		var message_id: int = part[1]
		var amount: int = value.get(key)
		fields.append(
			InformationText.row(key, InformationText.message(message_id, [IntOps.s16(amount)]))
		)
	if value.nation_id >= 0 and value.nation_id < NATION_NAMES.size():
		fields.append(
			InformationText.row(
				&"nation", InformationText.message(0x38a, [nation_name(value.nation_id)])
			)
		)
	if own:
		# 中文21B8F..21B9C：关联船存在时先以 39D 显示船名，再显示岗位（FLEET-5）。
		var linked: Ship = service.state.ship(linked_ship(service.state, id))
		if linked != null:
			fields.append(
				InformationText.row(
					&"ship", InformationText.message(0x39d, [InformationText.ship_name(linked)])
				)
			)
		var offsets: Array[int] = [0x3d56c, 0x3d56d, 0x3d572, 0x3d577, 0x3d57c, 0x3d581, 0x3d588]
		if int(value.post) < offsets.size():
			fields.append(
				InformationText.row(
					&"post",
					InformationText.message(0x380, [InformationText.main(offsets[value.post])])
				)
			)
	# 21DCF：工资只在雇佣名册找到该人时显示；主角不凭空造工资。
	var roster: int = service.state.party.person_ids.find(id)
	if roster >= 0 and roster < service.state.party.wages_tens.size():
		fields.append(
			InformationText.row(
				&"wage",
				InformationText.message(0x385, [service.state.party.wages_tens[roster] * 10])
			)
		)
	var skill_offsets: Array[int] = [0x3d5bc, 0x3d5c1, 0x3d5ca, 0x3d5cf, 0x3d5d4]
	var skill_keys: Array[String] = [
		"survey", "cartography", "gunnery", "accounting", "negotiation"
	]
	for index: int in skill_offsets.size():
		var row: Dictionary = InformationText.row(
			&"skill", InformationText.message(0x380, [InformationText.main(skill_offsets[index])])
		)
		row["active"] = value.skills.has(skill_keys[index])
		fields.append(row)
	if own and id == service.state.player.hero_id:
		for fame: HeroFame in service.state.hero_fame:
			if fame.id == id:
				var rank_name: TextRef = InformationText.rank_name(service.data, id, fame.rank)
				var rank: Dictionary = InformationText.row(
					&"rank", InformationText.message(0x380, [rank_name])
				)
				rank["titled"] = fame.rank > 0
				fields.append(rank)
	return {
		"valid": true,
		"person_id": id,
		"person": value,
		"title": InformationText.person_name(value),
		"fields": fields,
		# A3 旅馆人物卡三签（国籍、年龄、航海水平）另取原始值；名称照原版人物情报窗。
		"stats":
		{
			"age": value.age,
			"nav_exp": value.nav_exp,
			"abilities": abilities,
			"nation_id": value.nation_id,
			"nav_level": IntOps.s16(value.nav_level),
			"battle_level": IntOps.s16(value.battle_level),
			"portrait_selector": value.portrait_selector
		}
	}


## 中文21AAC..21B0E：按舰队 10 槽顺序只看活动船（+8 位 30h 为 10h）。船长是此人的船每次命中都改选
## （DX 置 1）；DX 仍为 0 时，主角指挥的活动船也改选。即取最后一艘此人的船，没有则最后一艘主角的船，
## 都没有返回 -1。
static func linked_ship(state: GameState, person_id: int) -> int:
	var fleet: Fleet = state.player_fleet()
	if fleet == null:
		return -1
	var chosen: int = -1
	var matched: bool = false
	for desc: FleetShip in fleet.ships:
		if desc.activity != 1 or desc.ship_uid < 0:
			continue
		var inv: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		if inv == null:
			continue
		if inv.captain_id == person_id:
			matched = true
			chosen = desc.ship_uid
		elif not matched and inv.captain_id == state.player.hero_id:
			chosen = desc.ship_uid
	return chosen


static func cargo(service: FleetService, uid: int) -> Dictionary:
	var vessel: Ship = service.state.ship(uid)
	var inv: ShipInventory = ShipRules.inventory(service.state, uid)
	if vessel == null or inv == null or service.data == null:
		return {"valid": false}
	var fields: Array[Dictionary] = []
	for index: int in mini(inv.cargo_goods_ids.size(), inv.cargo_amounts.size()):
		if inv.cargo_goods_ids[index] == -1:
			continue
		var definition: GoodsDef = service.data.goods(inv.cargo_goods_ids[index])
		if definition != null:
			var row: Dictionary = InformationText.row(
				&"cargo",
				InformationText.message(
					0x395, [definition.name, IntOps.s16(inv.cargo_amounts[index])]
				)
			)
			row["goods_id"] = inv.cargo_goods_ids[index]
			fields.append(row)
	return {
		"valid": true,
		"picture": StringName("original:ship_type:%d:card" % vessel.type_id),
		"title": InformationText.message(0x374, [InformationText.ship_name(vessel)]),
		"fields": fields
	}


static func lord(service: FleetService) -> Dictionary:
	var fame: HeroFame
	for candidate: HeroFame in service.state.hero_fame:
		if candidate.id == service.state.player.hero_id:
			fame = candidate
	if fame == null:
		return {"valid": false}
	var fields: Array[Dictionary] = []
	# RC-006（用户 10-26 定）：持有金钱一行写成“4 金块 9,986 金币”，金块为 0 只写金币；
	# 取代原版 0x38F“金币：”、0x390“金块：”两行（两行时金块行还会被可见行数截掉）。
	fields.append(InformationText.row(&"money", DisplayFormat.purse(service.state.player.money)))
	var amounts: Array[int] = [fame.trade, fame.piracy, fame.adventure]
	var labels: Array[int] = [0x616, 0x61b, 0x620]
	for index: int in amounts.size():
		fields.append(
			InformationText.row(
				&"fame",
				InformationText.message(
					0x392, [InformationText.menu(labels[index]), amounts[index]]
				)
			)
		)
	var nations: Array[int] = [0x3d58d, 0x3d594, 0x3d59b, 0x3d5a6, 0x3d5ab, 0x3d5b2]
	# RC-138：中文 CE66..CEBF 每国一行——0x393“国名　：”后接（低于 100 时先 0x394 切色）数值（11-16 起按规则分档取词、显示友好度本身），
	# 原版同一行画完；标签与数值同一行（RC-082 labeled），不再拆成两行让数值落到下一行。
	for index: int in mini(fame.relations.size(), nations.size()):
		var word: TextRef = relation_value(fame.relations[index])
		var row: Dictionary = InformationText.labeled(
			&"nation", InformationText.message(0x393, [InformationText.main(nations[index])]), word
		)
		# RC-139：原版关系低于 100 先插 0x394（ESC C2）切到色号 2；11-16 用户定颜色跟词走，只有“敌对”标红。
		var ink: int = relation_ink(word)
		fields.append(InformationText.inked(row, ink) if ink >= 0 else row)
	return {"valid": true, "title": InformationText.menu(0x399), "fields": fields}


## 玩家对各国的友好度（HeroFame.relations）按规则分档取词（用户 11-16 定方案 (i)，取代 11-15 的 |关系−100|）：
## 低于 SAFE_RELATION（可能撞上敌意事件）“敌对 N”，高于 JOIN_RELATION（入籍起点）“友好 N”，其间“中立 N”；
## N 是友好度本身。低于 100 的着色照旧由 inked 负责（原版色号）。
static func relation_value(relation: int) -> TextRef:
	if relation < HostileEntryRules.SAFE_RELATION:
		return TextRef.ui("info.relation_hostile", [relation])
	if relation > HostileEntryRules.JOIN_RELATION:
		return TextRef.ui("info.relation_friendly", [relation])
	return TextRef.ui("info.relation_neutral_value", [relation])


## 关系状态词的色号（用户 11-16 定：颜色跟词走）：“敌对”用原版色号 2（红），中立、友好照正文色（-1）。
## 玩家对各国、国与国两套关系都按取出的词定色，取色与取词同源。
static func relation_ink(word: TextRef) -> int:
	return HOSTILE_INK if word != null and word.id == &"ui:info.relation_hostile" else -1


## 国与国关系（NationState.relations）按外交规则分档取词：≤HOSTILE_MAX“敌对 N”、≥FRIENDLY_MIN“友好 N”、
## 其间“中立 N”；N 是关系值本身（用户 2026-11-16 定，线 3 指出以 30 为零点会与规则相反）。
static func nation_relation_value(relation: int) -> TextRef:
	if relation <= DiplomacyRules.HOSTILE_MAX:
		return TextRef.ui("info.relation_hostile", [relation])
	if relation >= DiplomacyRules.FRIENDLY_MIN:
		return TextRef.ui("info.relation_friendly", [relation])
	return TextRef.ui("info.relation_neutral_value", [relation])


static func fleet(service: FleetService, uid: int) -> Dictionary:
	var owner: Fleet = service.state.fleet(uid)
	if owner == null:
		return {"valid": false}
	var admiral: Person = service.state.person(owner.admiral_id)
	if admiral == null:
		return {"valid": false}
	if not owner.ships.any(func(desc: FleetShip) -> bool: return desc.activity == 1):
		return {
			"valid": true,
			"person": admiral,
			"title": InformationText.person_name(admiral),
			"fields": [InformationText.row(&"empty", InformationText.message(0x396))]
		}
	var summary: FleetSummary = (
		service.get_fleet_summary()
		if owner == service.state.player_fleet()
		else _enemy_summary(service, owner, admiral)
	)
	if not summary.valid:
		return {"valid": false}
	var fields: Array[Dictionary] = []
	fields.append(
		InformationText.row(
			&"admiral", InformationText.message(0x397, [InformationText.person_first(admiral)])
		)
	)
	fields.append(
		InformationText.row(&"navigation", InformationText.message(0x398, [admiral.nav_level]))
	)
	fields.append(
		InformationText.row(&"battle", InformationText.message(0x399, [admiral.battle_level]))
	)
	fields.append(
		InformationText.row(
			&"tacking_crew",
			InformationText.message(0x39a, [summary.tacking, IntOps.s16(summary.crew)])
		)
	)
	fields.append(
		InformationText.row(
			&"power_guns",
			InformationText.message(0x39b, [summary.power, IntOps.s16(summary.cannons)])
		)
	)
	fields.append(
		InformationText.row(
			&"durability_battles",
			InformationText.message(0x39c, [summary.durability, IntOps.s16(summary.battles)])
		)
	)
	var head: Ship = flagship(service.state, owner, owner == service.state.player_fleet())
	return {
		"valid": true,
		"title": InformationText.person_name(admiral),
		"fields": fields,
		"person": admiral,
		"picture": StringName("original:ship_type:%d:card" % head.type_id) if head != null else &""
	}


## 中文225F4..22614：敌队25/50分工、半容量载重、提督属性；无伪造库存或写入。
static func _enemy_summary(service: FleetService, owner: Fleet, admiral: Person) -> FleetSummary:
	var result: FleetSummary = FleetSummary.new()
	result.durability = 100
	var ordered: Array[FleetShip] = owner.ships.duplicate()
	ordered.sort_custom(ShipSlotRules._slot_less)
	var best: int = 10000
	var found: bool = false
	for desc: FleetShip in ordered:
		if desc.activity != 1:
			continue
		var vessel: Ship = service.state.ship(desc.ship_uid)
		if (
			vessel == null
			or service.data == null
			or desc.cannon_type < 0
			or desc.cannon_type >= CombatCoefficients.RANGES.size()
		):
			result.valid = false
			return result
		var kind: ShipTypeDef = service.data.ship_type(vessel.type_id)
		if kind == null:
			result.valid = false
			return result
		var sailing: SailingShip = SailingShip.new()
		sailing.ship_uid = vessel.uid
		sailing.crew = desc.crew
		sailing.navigation_percent = 50
		sailing.minimum_crew = kind.min_crew
		sailing.load = IntOps.div_trunc(kind.capacity, 2)
		sailing.capacity = kind.capacity
		sailing.power = desc.sails
		sailing.tacking = desc.rudder
		sailing.nav_level = admiral.nav_level
		sailing.seamanship = admiral.seamanship
		var player: Fleet = service.state.player_fleet()
		if player == null:
			result.valid = false
			return result
		sailing.coefficient = service.data.wind_coefficient(
			absi(service.state.voyage.wind_direction - player.heading), vessel.type_id, true
		)
		if not sailing.valid():
			result.valid = false
			return result
		var stages: Dictionary = SpeedRules.panel_stages(sailing)
		var score: int = stages["score"]
		if score < best:
			best = score
			result.tacking = desc.rudder
			result.power = desc.sails
			result.bottleneck_ship_uid = vessel.uid
		result.crew = IntOps.u16(result.crew + desc.crew)
		result.cannons = IntOps.u16(result.cannons + desc.cannons)
		result.durability = mini(result.durability, desc.durability)
		result.battles = IntOps.u16(
			(
				result.battles
				+ SummaryRules.battles(
					desc.crew,
					50,
					25,
					desc.durability,
					desc.cannons,
					CombatCoefficients.RANGES[desc.cannon_type],
					CombatCoefficients.STRENGTHS[desc.cannon_type]
				)
			)
		)
		found = true
	result.valid = found
	return result


## 观察与舰队档案使用同一艘旗舰，玩家优先取主角指挥的现役船。
static func flagship(state: GameState, fleet: Fleet, is_player: bool) -> Ship:
	var head: FleetShip = null
	for entry: FleetShip in fleet.ships:
		if entry.activity != 1 or state.ship(entry.ship_uid) == null:
			continue
		if is_player:
			var cargo: ShipInventory = ShipRules.inventory(state, entry.ship_uid)
			if cargo != null and cargo.captain_id == state.player.hero_id:
				return state.ship(entry.ship_uid)
		if head == null or entry.slot < head.slot:
			head = entry
	return state.ship(head.ship_uid) if head != null else null
