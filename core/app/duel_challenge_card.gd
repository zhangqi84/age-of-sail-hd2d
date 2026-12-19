# 海战接舷时的单挑卡（A2 海战子层第 13～15 帧，用户 11-11 选 B 方向，效果图 local/ui-spec/a2-battle/13_*_B.png、
# 15_*_B.png）：暗场，双方提督半身像对峙，中央羊皮纸卡（封蜡双剑）只写问句与按钮。
# 用户 11-12：不写胜败结果走向（只在第一次有用、之后冗余，留给玩家自己探索）；第 14 帧两行说明保留。
# 只是表现：作答仍走 UiPort.confirm（第 13 帧，是/否，原文 770）或 show_text（第 14 帧原文 771、第 15 帧原文
# MAIN 4747E，都不取随机）；经典皮肤照旧弹原文。文案依据：线 3 海战决斗问句定稿 2026-11-11。
class_name DuelChallengeCard
extends ConfirmCardSpec

const CARD_MENU: StringName = &"combat.duel_challenge"
## 第 13 帧：我方旗舰接舷敌方旗舰，问要不要决斗（是/否）。
const ASK: int = 0
## 第 14 帧：选了“是”但人数门没过，两行说明，点一下或按确认键才继续接舷（用户 11-24，RC-374；原来约 1.5 秒自动收起，容易看漏）。
const BLOCKED: int = 1
## 第 15 帧：敌方发起，只有“应战”。
const CHALLENGED: int = 2

var own_crew: int = -1
var enemy_crew: int = -1
var crew_hint: TextRef
var kind: int = ASK
## 左边、右边两张半身像的人物（第 13、14 帧我方在左；第 15 帧敌方在左）。
var left_person: Person
var right_person: Person
## 卡上的大字（问句或第 14 帧第一行）。
var headline: TextRef
## 大字下面的说明行：只有第 14 帧有（原文 771）。
var lines: Array[TextRef] = []


## 第 13 帧：问要不要决斗（援军船长也一样，不另写结果）。
static func offer(
	hero: Person, enemy: Person, own_crew: int = -1, enemy_crew: int = -1
) -> DuelChallengeCard:
	var card: DuelChallengeCard = _card(ASK, hero, enemy)
	if own_crew >= 0 and enemy_crew >= 0:
		card.own_crew = own_crew
		card.enemy_crew = enemy_crew
		if own_crew < enemy_crew:
			card.crew_hint = TextRef.ui("combat.duel_challenge.risk")
	card.headline = TextRef.ui("combat.duel_challenge.ask", [InformationText.person_name(enemy)])
	return card


## 第 14 帧：第一行新增，第二行引原文 771。
static func blocked(hero: Person, enemy: Person, original: TextRef) -> DuelChallengeCard:
	var card: DuelChallengeCard = _card(BLOCKED, hero, enemy)
	card.headline = TextRef.ui("combat.duel_challenge.blocked")
	card.lines = [original, TextRef.ui("duel.tutorial.ui.continue")]
	card.notice = true
	return card


## 第 15 帧：敌方提督在左；规则上不能拒绝，只有“应战”。
static func challenged(hero: Person, enemy: Person) -> DuelChallengeCard:
	var card: DuelChallengeCard = _card(CHALLENGED, enemy, hero)
	card.headline = TextRef.ui(
		"combat.duel_challenge.challenged", [InformationText.person_name(enemy)]
	)
	card.notice = true
	return card


static func _card(which: int, left: Person, right: Person) -> DuelChallengeCard:
	var card: DuelChallengeCard = DuelChallengeCard.new()
	card.id = CARD_MENU
	card.kind = which
	card.left_person = left
	card.right_person = right
	return card
