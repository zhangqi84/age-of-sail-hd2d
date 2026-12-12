# A3 ④ 占-04 签文卡（定稿帧 09）：居中一张卷轴底的信息卡，顶上是运势图案，标题是运势名，下面是“项目｜值”两栏
# （用户 11-15：数值要格式化，不贴整句），末尾一句原版短评。行名、档名由线 3 定（2026-11-15）。
# 数值都取规则层 FortuneReading（与流程同一算式），不扣费、不取随机；看完任意键收起。
# 占卜师只说一句引子就展开卡（主导 11-16），原版句子不再逐句念：带数值的进两栏，修辞句作卡内短评。
class_name FortuneCard
extends RefCounted

## 卷轴卡底（notice.major.decree，用户定稿帧 09 借用）。
const BACKDROP: StringName = &"notice.major.decree"
## 原版句号起点：人生运 302+档、朋友运运气 78+档、忠诚 793+档；爱情运 326..328 对应热恋、有望、尚浅。
const LIFE_FIRST: int = 302
const MATES_LUCK_FIRST: int = 78
const MATES_LOYALTY_FIRST: int = 793
const LOVE_FIRST: int = 326
const LOVE_NOBODY: int = 329
const FAME_GAP: int = 547
const FAME_ENOUGH: int = 754
## 各组档数（运气、忠诚按 /25 取档，属性越过 124 时并入最高档，不出空键）。
const TIERS: Dictionary = {"luck": 5, "favor": 3, "loyalty": 5}


## rows 为 InfoCardSpec.pairs 的行 [项目, 值]；comment 不为空时细线后加一句。
static func spec(kind: StringName, rows: Array, comment: TextRef = null) -> InfoCardSpec:
	var card: InfoCardSpec = InfoCardSpec.card(
		TextRef.ui("facility.fortune." + String(kind)),
		StringName("icon_lg.fortune." + String(kind)),
		InfoCardSpec.PLACE_CENTER
	)
	card.backdrop = BACKDROP
	if not rows.is_empty():
		card.pairs(rows)
	if comment != null:
		var closing: Array[TextRef] = [comment]
		card.rule().lines(closing)
	return card


## 事业运：航海水平、战斗水平差多少经验；爵位差多少名声或“名声已够”，海盗与爵位越表不出这一行。
static func career(reading: Dictionary) -> InfoCardSpec:
	var nav_gap: int = reading["nav_gap"]
	var battle_gap: int = reading["battle_gap"]
	var rows: Array = [
		[_name("nav"), TextRef.ui("fortune.card.exp_gap", [nav_gap])],
		[_name("battle"), TextRef.ui("fortune.card.exp_gap", [battle_gap])]
	]
	var fame_message: int = reading["fame_message"]
	if fame_message == FAME_GAP:
		var fame_gap: int = reading["fame_gap"]
		rows.append([_name("rank"), TextRef.ui("fortune.card.fame_gap", [fame_gap])])
	elif fame_message == FAME_ENOUGH:
		rows.append([_name("rank"), TextRef.ui("fortune.card.fame_enough")])
	return spec(&"career", rows)


## 人生运：运气五档（大凶……大吉），短评是原句。
static func life(reading: Dictionary) -> InfoCardSpec:
	var message: int = reading["message"]
	var rows: Array = [[_name("luck"), tier("luck", message - LIFE_FIRST)]]
	return spec(&"life", rows, FacilityText.message(message))


## 爱情运：好感三档；只在热恋（原版点名）时出姑娘的名字；本港没有可约的人只出一行。
static func love(reading: Dictionary) -> InfoCardSpec:
	var message: int = reading["message"]
	if message == LOVE_NOBODY:
		var nobody: Array = [[_name("port"), TextRef.ui("fortune.card.nobody")]]
		return spec(&"love", nobody, FacilityText.message(message))
	var rows: Array = []
	var args: Array = []
	if message == LOVE_FIRST:
		var npc_name: TextRef = reading["name"]
		args = [npc_name]
		rows.append([_name("girl"), npc_name])
	rows.append([_name("favor"), tier("favor", message - LOVE_FIRST)])
	return spec(&"love", rows, FacilityText.message(message, args))


## 朋友运：伙伴全名、运气五档、忠诚五档；两句原句的意思已在档里，不另加短评。
static func mates(reading: Dictionary, person: Person) -> InfoCardSpec:
	var luck: int = reading["luck_message"]
	var loyalty: int = reading["loyalty_message"]
	var rows: Array = [
		[_name("mate"), InformationText.person_name(person)],
		[_name("luck"), tier("luck", luck - MATES_LUCK_FIRST)],
		[_name("loyalty"), tier("loyalty", loyalty - MATES_LOYALTY_FIRST)]
	]
	return spec(&"mates", rows)


## 档名：fortune.card.<group>.<档>（运气 0..4、好感 0..2、忠诚 0..4）。
static func tier(group: String, index: int) -> TextRef:
	var count: int = TIERS.get(group, 1)
	return TextRef.ui("fortune.card.%s.%d" % [group, clampi(index, 0, count - 1)])


## 占卜师先说一句引子（“来看看你的××运……”），再展开签文卡；读档或离开设施后都不出。
## 主导 11-16 定：数值与原句都在卡上，不再逐句念一遍（DEC-MODERNIZE，用户 11-16 对签文卡的意见）。
static func present(d: FacilityDialog, card: InfoCardSpec) -> void:
	if not d.valid():
		return
	await d.ctx.ui.show_text(intro(card))
	if d.valid():
		await d.ctx.ui.choose(card)


## 引子：{0} 是运势名（facility.fortune.<kind>，即卡标题）。
static func intro(card: InfoCardSpec) -> TextRef:
	return TextRef.ui("fortune.card.intro", [card.title])


static func _name(key: String) -> TextRef:
	return TextRef.ui("fortune.card." + key)
