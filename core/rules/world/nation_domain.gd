# MOD08国家普通港扫描：中文1CC80..1CE19只扫描原版普通港0..99。
# 稳定ID集中映射；扩展港不借用原随机链或本国固定数组槽。
class_name NationDomain
extends RefCounted

const KINGDOMS: int = 6
const PIRATES: int = 6
const REGIONS: int = 8
const REGULAR_PORTS: int = 100
const ORIGINAL_PERSONS: int = 120
const FIRST_GENERIC: int = 6
const FLEETS_PER_NATION: int = 10


## 中文1D4F5..1E081的固定原版扫描域；内容包人物不借用原版随机链。
static func persons(state: GameState, data: GameData, first: int = 0) -> Array[Person]:
	var result: Array[Person] = []
	for index: int in range(first, ORIGINAL_PERSONS):
		var person: Person = state.person(data.id_of(StringName("original:person:%d" % index)))
		if person != null:
			result.append(person)
	return result


static func fleet_at(state: GameState, slot: int) -> Fleet:
	for fleet: Fleet in state.fleets:
		if fleet.slot == slot:
			return fleet
	return null


static func ship_at(fleet: Fleet, slot: int) -> FleetShip:
	for ship: FleetShip in fleet.ships:
		if ship.slot == slot:
			return ship
	return null


static func ports(data: GameData) -> Array[int]:
	var result: Array[int] = []
	for ordinal: int in range(REGULAR_PORTS):
		var identifier: int = data.id_of(StringName("original:port:%d" % ordinal))
		if identifier >= 0:
			result.append(identifier)
	return result


static func location(state: GameState, identifier: int) -> PortLocation:
	for row: PortLocation in state.port_locations:
		if row.id == identifier:
			return row
	return null


static func port(state: GameState, identifier: int) -> PortState:
	for row: PortState in state.ports:
		if row.id == identifier:
			return row
	return null


static func ordinal(data: GameData, identifier: int) -> int:
	var key: String = data.key_of(&"ports", identifier)
	return int(key.trim_prefix("original:port:")) if key.begins_with("original:port:") else -1


# 纯状态查询；K10规则不能依赖流程层writer。
static func nation(state: GameState, identifier: int) -> NationState:
	for row: NationState in state.nations:
		if row.id == identifier:
			return row
	return null


## 主角现属国；主角缺失时 -1。
static func hero_nation(state: GameState) -> int:
	var hero: Person = state.person(state.player.hero_id)
	return hero.nation_id if hero != null else -1


static func fame(state: GameState) -> HeroFame:
	for row: HeroFame in state.hero_fame:
		if row.id == state.player.hero_id:
			return row
	return null


# 中文38A4E..38E9D：国家组号与组内槽转换，不裁剪扩展输入。
static func fleet_slot(nation_id: int, position: int = 0) -> int:
	return nation_id * FLEETS_PER_NATION + position
