# MOD07-A:roster/hire-commit/dismiss；仅名册提交，谈判/报价归后续设施。
class_name RosterRules
extends RefCounted

const CAPACITY: int = 30  # 原版规则容量，不是人物ID上界。
## EN 2E66E忠诚门槛与2E748写回值相同，均为30。
const HARBOR_LOYALTY_FLOOR: int = 30
## EN 2E6A9：名册槽工资字节<19才劝阻（还能再提一档）。
const HARBOR_WAGE_LIMIT: int = 19
const SPOKESMAN_ORDER: Array[Person.Post] = [
	Person.Post.FIRST_MATE,
	Person.Post.ACCOUNTANT,
	Person.Post.CHIEF_NAVIGATOR,
	Person.Post.CAPTAIN,
	Person.Post.UNASSIGNED
]


static func free_slot(party: PartyState) -> int:
	for index: int in mini(CAPACITY, party.person_ids.size()):
		if party.person_ids[index] == -1:
			return index
	return -1


static func members(state: GameState) -> Array[Person]:
	var result: Array[Person] = []
	for identity: int in state.party.person_ids:
		var person: Person = state.person(identity)
		if person != null:
			result.append(person)  # 原版不去重，保留名册顺序。
	return result


static func recruit(state: GameState, identity: int, wage_tens: int) -> bool:
	var slot: int = free_slot(state.party)
	var person: Person = state.person(identity)
	var fleet: Fleet = state.player_fleet()
	# 正常招募先验容量，不能复现直接helper满员时只改人物的异常。
	if slot < 0 or fleet == null or person == null or person.post != Person.Post.UNEMPLOYED:
		return false
	if wage_tens < 0 or wage_tens > 20 or slot >= state.party.wages_tens.size():
		return false
	person.port_id = -1
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = fleet.uid
	person.post = Person.Post.UNASSIGNED
	person.loyalty = mini(100, person.loyalty + 10)
	state.party.person_ids[slot] = identity
	state.party.wages_tens[slot] = wage_tens
	return true


static func dismiss(state: GameState, identity: int) -> bool:
	var person: Person = state.person(identity)
	if person == null or identity == state.player.hero_id:
		return false
	var slot: int = state.party.person_ids.find(identity)
	if slot >= 0:
		state.party.person_ids[slot] = -1
		state.party.wages_tens[slot] = 0
	# 2E3C3：只移除第一个匹配；不整理名册、不清船、不套敌港四门。
	person.post = Person.Post.UNEMPLOYED
	person.fleet_link = Person.FleetLink.NONE
	person.fleet_uid = -1
	person.port_id = state.world.current_port_id
	return true


static func officer(state: GameState, post: Person.Post) -> Person:
	var result: Person
	for person: Person in members(state):
		if person.post == post:
			result = person  # MOD07-A:officer-lookup，最后一个匹配覆盖缓存。
	return result


static func assign_officer(state: GameState, identity: int, post: Person.Post) -> bool:
	var person: Person = state.person(identity)
	if not state.party.person_ids.has(identity) or person == null:
		return false
	if post not in [Person.Post.FIRST_MATE, Person.Post.ACCOUNTANT, Person.Post.CHIEF_NAVIGATOR]:
		return false
	if person.post == Person.Post.CAPTAIN or identity == state.player.hero_id:
		return false
	var previous: Person = officer(state, post)
	if previous != null:
		previous.post = Person.Post.UNASSIGNED
	person.post = post
	return true


static func drink_loyalty(
	previous: int, hero_affinity: int, target_affinity: int, bonus: bool
) -> int:
	return mini(
		100, previous + 6 * (3 if hero_affinity == target_affinity else 1) * (2 if bonus else 1)
	)


## MOD07-A:auto-captain-list（EN FC4:2FE9）：主角不任本队任一船长时先入表，
## 再按名册槽升序收duty>2的人；不去重，空槽跳过。
static func auto_captain_candidates(state: GameState) -> Array[int]:
	var result: Array[int] = []
	var hero_commands: bool = false
	var fleet: Fleet = state.player_fleet()
	if fleet != null:
		# 原版扫描10个船槽的船长字节，不看activity。
		for desc: FleetShip in fleet.ships:
			var cargo: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
			if cargo != null and cargo.captain_id == state.player.hero_id:
				hero_commands = true
	if not hero_commands:
		result.append(state.player.hero_id)
	for index: int in mini(CAPACITY, state.party.person_ids.size()):
		var person: Person = state.person(state.party.person_ids[index])
		if person != null and person.post > Person.Post.CAPTAIN:
			result.append(person.id)
	return result


## 通用发言者（EN 0:8F64）：岗位优先序3、4、5、2、6，各取名册首个匹配；
## 无匹配取最后一个非空槽，空名册返回-1。出处：economy-facilities
## upstream/game-details/buildings.md「Crew spokesmen」（0:8ED9查表）。
static func spokesman(state: GameState) -> int:
	var last: int = -1
	for post: Person.Post in SPOKESMAN_ORDER:
		for identity: int in state.party.person_ids:
			var person: Person = state.person(identity)
			if person != null and person.post == post:
				return identity
	for identity: int in state.party.person_ids:
		if state.person(identity) != null:
			last = identity
	return last


## MOD07-A:harbor-departure 两次确认均为是：该名册槽工资+1（u8），忠诚=30。
static func retain(state: GameState, slot: int) -> bool:
	if slot < 0 or slot >= mini(state.party.person_ids.size(), state.party.wages_tens.size()):
		return false
	var person: Person = state.person(state.party.person_ids[slot])
	if person == null:
		return false
	state.party.wages_tens[slot] = IntOps.u8(state.party.wages_tens[slot] + 1)
	person.loyalty = HARBOR_LOYALTY_FLOOR
	return true
