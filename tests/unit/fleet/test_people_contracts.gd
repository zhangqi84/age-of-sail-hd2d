# 需求：REQ-M07-PEOPLE   验收：ACC-M07-PEOPLE
# 期望值按 exports/people-fleet/dos-v1/effective-contracts.json 的 MOD07-A 合同手算，不取实现输出。
extends GutTest


func _state() -> GameState:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.party.person_ids.fill(-1)
	state.party.wages_tens.fill(0)
	return state


## ACC-M07-PEOPLE-C02
func test_age_byte_boundaries_zero_254_and_255() -> void:
	var people: Array[Person] = []
	for age: int in [0, 254, 255]:
		var person: Person = Person.new()
		person.age = age
		people.append(person)
	PersonAgingRules.yearly(people)
	assert_eq(people.map(func(person: Person) -> int: return person.age), [1, 255, 0])


## ACC-M07-PEOPLE-C05
func test_person_info_shows_all_seven_abilities_and_levels_as_raw_bytes() -> void:
	var state: GameState = _state()
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var person: Person = state.person(0)
	var values: Array[int] = [0, 100, 1, 99, 50, 7, 255]
	for index: int in InformationProjection.ABILITIES.size():
		person.set(InformationProjection.ABILITIES[index], values[index])
	person.luck = 77
	person.nav_level = 255
	person.battle_level = 101
	person.nav_exp = 0
	person.battle_exp = -32768
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var before: Dictionary = state.to_dict()
	var info: Dictionary = service.get_person_info(0, true)
	var stats: Dictionary = info["stats"]
	var abilities: Array = stats["abilities"]
	assert_eq(abilities, values, "七项能力按原BYTE显示，charm 255不钳100")
	var keys: Array[StringName] = []
	var args: Dictionary = {}
	for field: Dictionary in info["fields"]:
		var key: StringName = field["key"]
		keys.append(key)
		var ref: TextRef = field["value"]
		args[key] = ref.args
	# 21A39..21E10：年龄、七能力、航海等级/经验、战斗等级/经验；luck(+23)不在七行。
	assert_eq(
		keys.slice(0, 12),
		[
			&"age",
			&"leadership",
			&"seamanship",
			&"knowledge",
			&"intuition",
			&"courage",
			&"swordplay",
			&"charm",
			&"nav_level",
			&"nav_exp",
			&"battle_level",
			&"battle_exp"
		]
	)
	assert_false(keys.has(&"luck"))
	var nav_args: Array = args[&"nav_level"]
	var battle_args: Array = args[&"battle_level"]
	var exp_args: Array = args[&"battle_exp"]
	assert_eq(nav_args, [255])
	assert_eq(battle_args, [101])
	assert_eq(exp_args, [-32768])
	assert_eq(state.to_dict(), before)


## ACC-M07-PEOPLE-C06、ACC-M07-PEOPLE-C23
func test_hire_precheck_order_49_then_140_then_141_and_lodge_skips_loyalty() -> void:
	var state: GameState = _state()
	var person: Person = state.person(1)
	person.post = Person.Post.FIRST_MATE
	person.loyalty = 0
	state.party.person_ids.fill(2)
	# 非零岗位先于满员与忠诚。
	assert_eq(WageRules.precheck(state, 1, true), 49)
	person.post = Person.Post.UNEMPLOYED
	assert_eq(WageRules.precheck(state, 1, true), 140)
	assert_eq(WageRules.precheck(state, 1, false), 140, "旅馆也先查30名册满员")
	state.party.person_ids[29] = -1
	person.loyalty = 30
	assert_eq(WageRules.precheck(state, 1, true), 141, "酒馆要求忠诚>30")
	assert_eq(WageRules.precheck(state, 1, false), 0, "旅馆flag0跳过忠诚门")
	person.loyalty = 31
	assert_eq(WageRules.precheck(state, 1, true), 0)


## ACC-M07-PEOPLE-C24、ACC-M07-PEOPLE-C06
func test_hire_score_earliest_best_seven_and_signed_rank_term() -> void:
	var hero: Person = Person.new()
	hero.nav_level = 255
	hero.battle_level = 255
	hero.seamanship = 100
	hero.charm = 100
	var candidate: Person = Person.new()
	for field: StringName in GrowthRules.ATTRIBUTES:
		candidate.set(field, 10)
	# seamanship与knowledge并列70取先者；luck不在前七项。
	candidate.seamanship = 70
	candidate.knowledge = 70
	candidate.luck = 100
	candidate.nav_level = 3
	candidate.battle_level = 2
	assert_eq(WageRules.best_attribute(candidate, false), &"seamanship")
	assert_eq(WageRules.candidate_score(candidate), 350)
	# P=510*100=51000；rank1：s16(51000)=-14536，trunc(/10)=-1453，T=u16(49547)。
	var rng: TestSequenceRng = TestSequenceRng.new([19])
	assert_true(WageRules.qualifies(candidate, hero, 1, rng))
	assert_eq(rng.bounds, [20])
	# C=500*100=50000 >= 49547；若按无限精度 T=56100 会误判合格。
	candidate.nav_level = 250
	candidate.battle_level = 250
	candidate.seamanship = 100
	assert_false(WageRules.qualifies(candidate, hero, 1, TestSequenceRng.new([0])))
	# rank3：low16(153000)=21928，/10=2192，T=53192；charm 255 取为最佳能力，C=208*255=53040。
	candidate.seamanship = 10
	candidate.knowledge = 10
	candidate.charm = 255
	candidate.nav_level = 104
	candidate.battle_level = 104
	assert_eq(WageRules.best_attribute(candidate, false), &"charm")
	assert_true(WageRules.qualifies(candidate, hero, 3, TestSequenceRng.new([19])))
	# 无符号严格小于：C+R20 低16位等于T时不合格。
	var equal: Person = Person.new()
	equal.leadership = 100
	equal.nav_level = 255
	equal.battle_level = 255
	var flat_hero: Person = Person.new()
	flat_hero.leadership = 100
	flat_hero.nav_level = 255
	flat_hero.battle_level = 255
	assert_false(WageRules.qualifies(equal, flat_hero, 0, TestSequenceRng.new([0])))


## ACC-M07-PEOPLE-C07
func test_wage_quote_vectors_signed_quotient_then_unsigned_min() -> void:
	# 10*min_u16(20, u16(trunc(score/400)+R3+1))。
	var vectors: Array[Array] = [
		[0, 0, 10], [399, 2, 30], [400, 0, 20], [8000, 2, 200], [7600, 0, 200]
	]
	for row: Array in vectors:
		var score: int = row[0]
		var roll: int = row[1]
		var expected: int = row[2]
		var rng: TestSequenceRng = TestSequenceRng.new([roll])
		assert_eq(WageRules.quote(score, rng), expected, str(row))
		assert_eq(rng.bounds, [3])
	# 异常负分0xFFFF：s16=-1，trunc(-1/400)=0，0+R0+1=1。
	assert_eq(WageRules.quote(0xFFFF, TestSequenceRng.new([0])), 10)


## ACC-M07-PEOPLE-C25
func test_hire_commit_writes_fields_and_caps_loyalty_at_100() -> void:
	var state: GameState = _state()
	var person: Person = state.person(3)
	person.post = Person.Post.UNEMPLOYED
	person.loyalty = 95
	person.port_id = 0
	state.party.person_ids[0] = 9
	state.party.wages_tens[1] = 77
	assert_true(RosterRules.recruit(state, 3, 12))
	assert_eq(person.port_id, -1)
	assert_eq(person.fleet_uid, state.player_fleet().uid)
	assert_eq(person.post, Person.Post.UNASSIGNED)
	assert_eq(person.loyalty, 100)
	assert_eq(state.party.person_ids[1], 3, "写入第一个空位")
	assert_eq(state.party.wages_tens[1], 12)
	# 非零岗位的人物不能经普通提交再次加入。
	assert_false(RosterRules.recruit(state, 3, 12))


## ACC-M07-PEOPLE-C16
func test_roster_order_no_dedup_and_empty_slot_wage_ignored() -> void:
	var state: GameState = _state()
	state.party.person_ids[3] = 5
	state.party.person_ids[1] = 7
	state.party.person_ids[8] = 5
	state.party.wages_tens[0] = 200
	state.party.wages_tens[1] = 1
	state.party.wages_tens[3] = 2
	state.party.wages_tens[8] = 3
	var ids: Array = RosterRules.members(state).map(func(person: Person) -> int: return person.id)
	assert_eq(ids, [7, 5, 5])
	assert_eq(WageRules.total(state.party), 60, "空槽工资200不计，重复项逐次计")


## ACC-M07-PEOPLE-C17
func test_officer_lookup_last_matching_roster_slot_wins() -> void:
	var state: GameState = _state()
	state.person(9).post = Person.Post.FIRST_MATE
	state.person(4).post = Person.Post.FIRST_MATE
	state.party.person_ids[0] = 9
	state.party.person_ids[3] = 4
	assert_eq(RosterRules.officer(state, Person.Post.FIRST_MATE).id, 4)
	state.party.person_ids[0] = 4
	state.party.person_ids[3] = 9
	assert_eq(RosterRules.officer(state, Person.Post.FIRST_MATE).id, 9, "按名册槽序而非人物ID")
	assert_null(RosterRules.officer(state, Person.Post.ACCOUNTANT))


## ACC-M07-PEOPLE-C18
func test_job_assignment_refuses_captain_and_moves_old_holders_to_unassigned() -> void:
	var state: GameState = _state()
	for id: int in [1, 2, 3]:
		state.party.person_ids[id] = id
	state.person(1).post = Person.Post.FIRST_MATE
	state.person(2).post = Person.Post.ACCOUNTANT
	state.person(3).post = Person.Post.CAPTAIN
	var before: Dictionary = state.to_dict()
	assert_false(RosterRules.assign_officer(state, 3, Person.Post.FIRST_MATE), "duty2拒绝")
	assert_false(RosterRules.assign_officer(state, 0, Person.Post.FIRST_MATE), "名册不含主角")
	assert_false(RosterRules.assign_officer(state, 50, Person.Post.FIRST_MATE), "非名册人物")
	assert_eq(state.to_dict(), before, "拒绝在任何岗位写入之前")
	# 账房改任大副：旧大副变6，原账房缓存清空。
	assert_true(RosterRules.assign_officer(state, 2, Person.Post.FIRST_MATE))
	assert_eq(state.person(1).post, Person.Post.UNASSIGNED)
	assert_eq(state.person(2).post, Person.Post.FIRST_MATE)
	assert_null(RosterRules.officer(state, Person.Post.ACCOUNTANT))
	# 同一人同一岗位允许，结果仍在岗。
	assert_true(RosterRules.assign_officer(state, 2, Person.Post.FIRST_MATE))
	assert_eq(state.person(2).post, Person.Post.FIRST_MATE)


## ACC-M07-PEOPLE-C20
func test_captain_swap_fallback_demotes_old_and_keeps_admiral_duty() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = _state()
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var second: int = service.acquire_ship(0, &"test")
	var stale: int = service.acquire_ship(0, &"test")
	state.party.person_ids[0] = 1
	state.party.person_ids[1] = 2
	state.party.person_ids[2] = 3
	ShipRules.inventory(state, 2000).captain_id = 0
	ShipRules.inventory(state, second).captain_id = 1
	ShipRules.inventory(state, stale).captain_id = 3
	service.descriptor(stale).activity = 0
	state.person(0).post = Person.Post.ADMIRAL
	state.person(1).post = Person.Post.CAPTAIN
	state.person(2).post = Person.Post.UNASSIGNED
	state.person(3).post = Person.Post.CAPTAIN
	# 替补duty6：旧船长降6，替补成2。
	assert_true(ShipSlotRules.assign_captain(state, 2, second))
	assert_eq(state.person(1).post, Person.Post.UNASSIGNED)
	assert_eq(state.person(2).post, Person.Post.CAPTAIN)
	assert_eq(ShipRules.inventory(state, second).captain_id, 2)
	# duty2但只指挥非活动船：不匹配，走后备；非活动船的旧船长字段不清理。
	assert_true(ShipSlotRules.assign_captain(state, 3, second))
	assert_eq(state.person(2).post, Person.Post.UNASSIGNED)
	assert_eq(state.person(3).post, Person.Post.CAPTAIN)
	assert_eq(ShipRules.inventory(state, stale).captain_id, 3)
	# duty1主角匹配活动船：交换，不改双方岗位。
	assert_true(ShipSlotRules.assign_captain(state, 0, second))
	assert_eq(ShipRules.inventory(state, second).captain_id, 0)
	assert_eq(ShipRules.inventory(state, 2000).captain_id, 3)
	assert_eq(state.person(0).post, Person.Post.ADMIRAL)
	assert_eq(state.person(3).post, Person.Post.CAPTAIN)


## ACC-M07-PEOPLE-C22
func test_auto_captain_list_hero_suppressed_by_inactive_captain_then_roster_duty_over_two() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = _state()
	state.person(0).post = Person.Post.ADMIRAL
	state.party.person_ids[1] = 4
	state.party.person_ids[2] = 6
	state.person(4).post = Person.Post.FIRST_MATE
	state.person(6).post = Person.Post.UNASSIGNED
	var reserved: int = ScriptFleetRules.reserve(state, data, 0)
	assert_gt(reserved, 0)
	# 主角在非活动船的船长字段仍算出现；原版扫描全部十个字段，不测活动位。
	ShipRules.descriptor(state, 2000).activity = 0
	assert_eq(ScriptFleetRules.activate(state, "甲"), reserved)
	assert_eq(ShipRules.inventory(state, reserved).captain_id, 4, "名册槽序第一个duty>2，含官员")
	assert_eq(state.person(4).post, Person.Post.CAPTAIN)
	# 主角不在任何船长字段时排在首位。
	var other: GameState = _state()
	other.person(0).post = Person.Post.ADMIRAL
	other.party.person_ids[0] = 4
	other.person(4).post = Person.Post.UNASSIGNED
	ShipRules.inventory(other, 2000).captain_id = 4
	var next: int = ScriptFleetRules.reserve(other, data, 0)
	assert_eq(ScriptFleetRules.activate(other, "乙"), next)
	assert_eq(ShipRules.inventory(other, next).captain_id, 0)
	assert_eq(other.person(0).post, Person.Post.ADMIRAL)


## ACC-M07-PEOPLE-C27
func test_dismiss_without_roster_entry_still_writes_person_fields() -> void:
	var state: GameState = _state()
	state.world.current_port_id = 0
	var person: Person = state.person(8)
	person.post = Person.Post.UNASSIGNED
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = state.player_fleet().uid
	person.port_id = -1
	person.loyalty = 33
	state.party.person_ids[4] = 7
	state.party.wages_tens[4] = 5
	assert_true(RosterRules.dismiss(state, 8))
	assert_eq(person.post, Person.Post.UNEMPLOYED)
	assert_eq(person.fleet_link, Person.FleetLink.NONE)
	assert_eq(person.fleet_uid, -1)
	assert_eq(person.port_id, 0)
	assert_eq(person.loyalty, 33, "忠诚/性格不改")
	assert_eq(state.party.person_ids[4], 7)
	assert_eq(state.party.wages_tens[4], 5)


## ACC-M07-PEOPLE-C29
func test_payroll_loyalty_uses_all_eight_attributes_and_clamps_both_ends() -> void:
	var state: GameState = _state()
	state.person(0).leadership = 100
	state.party.person_ids[0] = 1
	state.party.person_ids[1] = 2
	state.party.wages_tens[0] = 20
	state.party.wages_tens[1] = 0
	for id: int in [1, 2]:
		for field: StringName in GrowthRules.ATTRIBUTES:
			state.person(id).set(field, 0)
	state.person(1).luck = 10
	state.person(1).loyalty = 99
	state.person(2).luck = 100
	state.person(2).loyalty = 5
	state.person(0).leadership = 100
	# 99+40-10+100→100；另一人 5+0-100+100=5。
	WageRules.apply_personnel(state, true)
	assert_eq(state.person(1).loyalty, 100)
	assert_eq(state.person(2).loyalty, 5)
	assert_false(state.person(1).wage_arrears)
	state.person(0).leadership = 0
	# 5+0-100+0→0；已付或未付都更新忠诚。
	WageRules.apply_personnel(state, false)
	assert_eq(state.person(2).loyalty, 0)
	assert_eq(state.person(1).loyalty, 100, "忠诚100跳过写入")
	assert_true(state.person(2).wage_arrears)


## ACC-M07-PEOPLE-C33
func test_script_join_uses_first_free_slot_and_full_roster_is_partial_join() -> void:
	var state: GameState = _state()
	state.person(0).port_id = 12
	state.party.person_ids[0] = 3
	var person: Person = state.person(5)
	person.post = Person.Post.UNEMPLOYED
	assert_true(ScriptFleetRules.join(state, 5))
	assert_eq(state.party.person_ids[1], 5)
	assert_eq(person.post, Person.Post.UNASSIGNED)
	assert_eq(person.fleet_uid, state.player_fleet().uid)
	assert_eq(person.port_id, 12)
	state.party.person_ids.fill(3)
	var full: Person = state.person(6)
	var before: Array[int] = state.party.person_ids.duplicate()
	assert_true(ScriptFleetRules.join(state, 6), "满名册仍改人物字段，不回滚")
	assert_eq(state.party.person_ids, before)
	assert_eq(full.post, Person.Post.UNASSIGNED)
	assert_eq(full.fleet_uid, state.player_fleet().uid)
	assert_eq(full.port_id, 12)
