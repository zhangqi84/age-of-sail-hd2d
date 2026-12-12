# MOD07-A:hire-precheck/hire-commit/payroll；unsigned16最小值更正见R02。
class_name WageRules
extends RefCounted

## #317 中文9076传给9010的岗位顺序。
const SPEAKER_POSTS: Array[int] = [
	Person.Post.ACCOUNTANT,
	Person.Post.FIRST_MATE,
	Person.Post.CHIEF_NAVIGATOR,
	Person.Post.CAPTAIN,
	Person.Post.UNASSIGNED
]


static func best_attribute(person: Person, include_luck: bool) -> StringName:
	var best: StringName = GrowthRules.ATTRIBUTES[0]
	var count: int = 8 if include_luck else 7
	for index: int in count:
		var field: StringName = GrowthRules.ATTRIBUTES[index]
		var value: int = person.get(field)
		var best_value: int = person.get(best)
		if value > best_value:
			best = field
	return best


static func precheck(state: GameState, person_id: int, pub: bool) -> int:
	var candidate: Person = state.person(person_id)
	if candidate == null or candidate.post != Person.Post.UNEMPLOYED:
		return 49
	if RosterRules.free_slot(state.party) < 0:
		return 140
	if pub and candidate.loyalty <= 30:
		return 141
	return 0


static func candidate_score(candidate: Person) -> int:
	var field: StringName = best_attribute(candidate, false)
	var attribute: int = candidate.get(field)
	return IntOps.u16((candidate.nav_level + candidate.battle_level) * attribute)


static func qualifies(candidate: Person, hero: Person, rank: int, rng: GameRng) -> bool:
	var field: StringName = best_attribute(candidate, false)
	var score: int = candidate_score(candidate)
	var hero_attribute: int = hero.get(field)
	var player_score: int = IntOps.u16((hero.nav_level + hero.battle_level) * hero_attribute)
	var target: int = IntOps.u16(
		player_score + IntOps.div_trunc(IntOps.s16(player_score * rank), 10)
	)
	return IntOps.u16(score + rng.roll(20, &"fleet.hire.qualification")) < target


static func quote(score: int, rng: GameRng) -> int:
	var tens: int = IntOps.u16(
		IntOps.div_trunc(IntOps.s16(score), 400) + rng.roll(3, &"fleet.hire.wage") + 1
	)
	return 10 * mini(20, tens)


static func total(party: PartyState) -> int:
	var amount: int = 0
	for index: int in party.person_ids.size():
		if party.person_ids[index] != -1:
			amount = IntOps.u32(amount + IntOps.u8(party.wages_tens[index]))
	return IntOps.u32(amount * 10)


## 资金写入由K08执行；本规则只修改K09人物，重复槽逐次计算、不清历史欠薪位。
static func apply_personnel(state: GameState, paid: bool) -> void:
	var hero: Person = state.person(state.player.hero_id)
	for index: int in state.party.person_ids.size():
		var person: Person = state.person(state.party.person_ids[index])
		if person == null:
			continue
		if not paid:
			person.wage_arrears = true
		if person.loyalty == 100:
			continue
		var maximum: int = person.get(best_attribute(person, true))
		var wage: int = IntOps.u8(state.party.wages_tens[index])
		person.loyalty = clampi(person.loyalty + 2 * wage - maximum + hero.leadership, 0, 100)


## #317 中文9010（25B9F经9076调用）：按岗位会计、副官、航海长、船长、未分配的顺序取名册中
## 第一个该岗位者；都没有时返回最后检查到的非空槽人物，名册全空为-1。
static func speaker(state: GameState) -> int:
	return speaker_by(state, SPEAKER_POSTS)


## 9010 本体：BX 顺序表由调用方给（9076 会计优先、909B 副官优先，ART-12）。
static func speaker_by(state: GameState, posts: Array[int]) -> int:
	var last: int = -1
	for post: int in posts:
		for identity: int in state.party.person_ids:
			if identity < 0:
				continue
			last = identity
			var person: Person = state.person(identity)
			if person != null and person.post == post:
				return identity
	return last


## #317 中文25C2A..25C4D：忠诚 = min_u16(100, (新薪-现薪)/5 + 忠诚)，无符号除。
static func raised_loyalty(loyalty: int, old_wage: int, new_wage: int) -> int:
	var gain: int = IntOps.div_trunc(IntOps.u16(new_wage - old_wage), 5)
	return mini(100, IntOps.u16(gain + loyalty))
