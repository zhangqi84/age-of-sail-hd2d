# 需求：REQ-M03-STATE、REQ-M03-LIFETIME   验收：ACC-M03-STATE、ACC-M03-LIFETIME、ACC-M03-RNG
# M3-A：真实模板抽查；期望数字抄自研究 state-catalog/dos-v1/state/records.json
# （persons/fleets 记录原字节解码）与 MOD05 dos-v2 四舰队位合同，不取自本仓库转换器。
extends GutTest

# persons:1C..25 十项能力/等级与 persons:26/28 两个有符号经验。
const PERSONS: Dictionary = {
	0: [78, 75, 73, 85, 82, 82, 89, 50, 1, 1, 0, 0],
	60: [81, 78, 89, 73, 68, 80, 70, 51, 7, 16, 153, 71],
	119: [51, 69, 48, 83, 87, 67, 50, 75, 1, 2, 110, 25]
}
const PERSON_KEYS: Array[String] = [
	"leadership",
	"seamanship",
	"knowledge",
	"intuition",
	"courage",
	"swordplay",
	"charm",
	"luck",
	"nav_level",
	"battle_level",
	"nav_exp",
	"battle_exp"
]
# fleets:00/02/04 与 fleets:26；0C 原字分别为 0000、4100、4000。
const FLEETS: Dictionary = {
	0: [118, 358, 0, 0, false], 35: [193, 262, 240, 29, true], 69: [1961, 578, 144, 5, false]
}

var _state: GameState


func before_all() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		return
	_state = GameState.template_state(GameData.load_from(root))


func _ready_state() -> bool:
	if OS.get_environment("NEWKOUKAI2_DATA").is_empty():
		pending("需本机生成数据，不提交原版派生表")
		return false
	assert_not_null(_state)
	return _state != null


## ACC-M03-STATE-C13
func test_template_first_middle_last_records_match_research_bytes() -> void:
	if not _ready_state():
		return
	assert_eq(_state.persons.size(), 120)
	assert_eq(_state.fleets.size(), 70)
	assert_eq(_state.discoveries.size(), 100)
	assert_eq(_state.items.size(), 100)
	assert_eq(_state.used_ship_stock.size(), 3)
	for index: int in PERSONS:
		var person: Person = _state.person(index)
		var expected: Array = PERSONS[index]
		for key: int in PERSON_KEYS.size():
			var actual: int = person.get(PERSON_KEYS[key])
			var wanted: int = expected[key]
			assert_eq(actual, wanted, "%d %s" % [index, PERSON_KEYS[key]])
	for slot: int in FLEETS:
		var fleet: Fleet = _state.fleets[slot]
		var expected: Array = FLEETS[slot]
		assert_eq(fleet.slot, slot)
		var actual_fleet: Array = [
			fleet.world_x,
			fleet.world_y,
			fleet.target_x,
			fleet.home_port_id,
			fleet.route_view_preserved
		]
		assert_eq(actual_fleet, expected)
	var reserved: int = 0
	for person: Person in _state.persons:
		if person.fleet_link == Person.FleetLink.RESERVED_FE:
			reserved += 1
			assert_eq(person.fleet_uid, -1)
	# 820条初始对象引用中10条人物舰队值为FE，只保留特殊值。
	assert_eq(reserved, 10)


## ACC-M03-LIFETIME-C01
func test_fleet_0100_template_bits_and_other_three_bits_zero() -> void:
	if not _ready_state():
		return
	for fleet: Fleet in _state.fleets:
		assert_eq(fleet.route_view_preserved, fleet.slot >= 1 and fleet.slot <= 58, str(fleet.slot))
		assert_false(fleet.route_reserved_a or fleet.route_reserved_b or fleet.route_reserved_c)


## ACC-M03-RNG-C10
func test_template_rng_domains_start_from_research_initial_values() -> void:
	if not _ready_state():
		return
	assert_eq(_state.rng.main.seed_state, 0)
	assert_eq(_state.rng.story.seed_state, 1)


## ACC-M03-STATE-C13
## RC-079：模板 CAA 年、CAB 月、CAC 日、CAD tick（中文1B37C 搬到 532..535）；开局 1522年5月17日。
func test_template_calendar_starts_1522_may_17() -> void:
	if not _ready_state():
		return
	var calendar: Calendar = _state.calendar
	assert_eq([calendar.year_offset, calendar.month, calendar.day, calendar.tick], [21, 4, 16, 24])
