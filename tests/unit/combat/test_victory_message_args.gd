# 需求：REQ-M10-RESULT   验收：无（RC-364 回归：胜利消息 833 缺六个参数，国名表越界兜底“敌”）
# 中文 MAIN 158FC..15953：833 依次代入主角首名、姓、对手提督舰队槽 ÷10 的国名、年、月、日；
# 终局日志存同一条带参数的引用。国名表只有七项，越界不读邻接技能名，读作“敌”并报诊断。
extends GutTest

const SPAIN: int = 1
const PIRATE: int = 6


func _session(raw_fleet_index: int) -> BattleSession:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var admiral: Person = session.state.person(DiplomacyFlow.opponent(session).admiral_id)
	admiral.raw_fleet_index = raw_fleet_index
	session.state.calendar.year_offset = 21
	session.state.calendar.month = 4
	session.state.calendar.day = 9
	return session


func _ref(value: Variant) -> TextRef:
	var ref: TextRef = value
	return ref


func _id(value: Variant) -> StringName:
	return _ref(value).id


func _hero(session: BattleSession) -> Person:
	return session.state.person(session.state.player.hero_id)


func _assert_names(args: Array, hero: Person, note: String) -> void:
	assert_eq(args.size(), 6, "%s：六个参数" % note)
	var first: TextRef = args[0]
	var last: TextRef = args[1]
	assert_eq(String(first.id), hero.first_name_text_id, "%s：{0} 首名" % note)
	assert_eq(String(last.id), hero.last_name_text_id, "%s：{1} 姓" % note)
	assert_eq(args.slice(3), [1522, 5, 10], "%s：{3}{4}{5} 年月日" % note)


func test_spain_fleet_name() -> void:
	var session: BattleSession = _session(SPAIN * 10 + 3)
	var args: Array = OutcomeFlow.victory_args(session)
	_assert_names(args, _hero(session), "西班牙")
	assert_eq(_id(args[2]), _id(CombatText.nation(SPAIN)), "{2} 西班牙")


func test_pirate_fleet_name() -> void:
	var session: BattleSession = _session(PIRATE * 10)
	var args: Array = OutcomeFlow.victory_args(session)
	_assert_names(args, _hero(session), "海盗")
	assert_eq(_id(args[2]), _id(CombatText.nation(PIRATE)), "{2} 海盗")


func test_out_of_table_reads_enemy() -> void:
	var session: BattleSession = _session(70)
	Diagnostics.clear()
	var args: Array = OutcomeFlow.victory_args(session)
	_assert_names(args, _hero(session), "越界")
	assert_eq(_id(args[2]), &"ui:combat.nation.unknown", "{2} 越界读作“敌”")
	var reported: bool = false
	for row: Dictionary in Diagnostics.history():
		var data: Dictionary = row["data"]
		if row["code"] == &"combat.nation_name_missing" and data.get("id") == 7:
			reported = true
	assert_true(reported, "越界报 combat.nation_name_missing")


## 显示的 833 与终局日志里存的是同一条带参数的引用。
func test_message_and_log_carry_args() -> void:
	var answers: Array[Dictionary] = []
	for id: int in [833, 560]:
		answers.append({"expect": "show_text:" + String(CombatText.message(id).id)})
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	session.services.world = null
	session.state.person(DiplomacyFlow.opponent(session).admiral_id).raw_fleet_index = SPAIN * 10
	await OutcomeFlow.terminal(session, 0)
	assert_eq(session.battle.log.size(), 1, "终局日志一条")
	var logged: TextRef = session.battle.log[0]
	assert_eq(logged.id, CombatText.message(833).id)
	assert_eq(logged.args.size(), 6, "日志引用带六个参数")
	assert_eq(_id(logged.args[2]), _id(CombatText.nation(SPAIN)))
	var emitted: Array = []
	for event: GameEvent in session.ctx.events.history():
		if event.type == &"combat.log":
			emitted.append(event.data["text"])
	assert_eq(emitted.size(), 1, "combat.log 一次")
	assert_eq(_ref(emitted[0]).args.size(), 6, "combat.log 文本带参数")
