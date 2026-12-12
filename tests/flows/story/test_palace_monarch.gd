# 验收：无（主导 11-11 派单：王宫君主头像取法，无验收族编号）
# 原版 2fd9:acda：王宫君主 = 港口记录 +15h 低 3 位（控制国）→ 名人第 国+10 条 → 该条 +12h 头像号。
# 核心 StageResolver.palace_monarch 按港口当前控制国解析，界面不再写死港口表。
extends GutTest

## 原版初始名册里各国君主的头像号（研究证据：名人第 10～15 条 +12h）。
const CAPITAL_FACES: Dictionary = {0: 20, 1: 24, 2: 29, 3: 27, 4: 37, 5: 28}

var _data: GameData


func before_all() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if not root.is_empty():
		_data = GameData.load_from(root)


func test_each_capital_palace_shows_its_monarch() -> void:
	if _data == null:
		pending("本机原版转换数据未配置")
		return
	var state: GameState = GameState.from_dict(_data.initial_state())
	for nation: int in CAPITAL_FACES:
		var face: int = CAPITAL_FACES[nation]
		var capital: int = state.nations[nation].capital_port_id
		var owner: int = NationDomain.location(state, capital).nation_id
		assert_eq(owner, nation, "首都 %d 开局归本国" % capital)
		var cue: StageCue = StageResolver.palace_monarch(state, owner)
		assert_not_null(cue, "首都 %d 有君主" % capital)
		assert_eq(cue.kind, StageCue.Kind.NOTABLE)
		assert_eq(cue.id, nation + DialogPortrait.KING_NOTABLE_OFFSET, "名人第 国+10 条")
		assert_eq(cue.face, face, "首都 %d 的君主头像" % capital)
		assert_true(cue.name is TextRef, "名牌取名人名")
		assert_eq(FacilityView.monarch_portrait(cue), PortraitIds.kao(face), "界面照 cue 取立绘")


func test_monarch_follows_port_owner_change() -> void:
	if _data == null:
		pending("本机原版转换数据未配置")
		return
	var state: GameState = GameState.from_dict(_data.initial_state())
	var lisbon: int = state.nations[0].capital_port_id
	NationDomain.location(state, lisbon).nation_id = 3
	var owner: int = NationDomain.location(state, lisbon).nation_id
	var english: int = CAPITAL_FACES[3]
	assert_eq(StageResolver.palace_monarch(state, owner).face, english, "易主后换成新控制国的君主")


## 名册改了头像号（扩展包或剧情换人）就跟着换，不写死号码。
func test_monarch_reads_roster_not_fixed_numbers() -> void:
	var state: GameState = GameState.new()
	var king: Notable = Notable.new()
	king.id = DialogPortrait.king_notable(3)
	king.portrait_id = 99
	king.name_text_id = "fixture:king"
	state.notables.append(king)
	var cue: StageCue = StageResolver.palace_monarch(state, 3)
	assert_eq(cue.face, 99)
	assert_eq(FacilityView.monarch_portrait(cue), PortraitIds.kao(99))
	assert_null(StageResolver.palace_monarch(state, 0), "名册里没有这一国的君主")
	assert_null(StageResolver.palace_monarch(state, -1), "港口无控制国")
	assert_eq(FacilityView.monarch_portrait(null), &"", "没有君主不显示人物")
