# A3 ④ 会-07 国家情报卡（定稿帧 07）：子面板区一张信息卡，标题“××情报”、本国国旗；两栏是贸易收益与对你的友好度，
# 细线下逐国列出这一国对各国的关系（国旗、国名、数值），同盟、封锁作行尾纸签。
# 数值取 NationalInfo 缓存（不现场重算、不取随机）。用户 11-16 定：两套关系都按规则分档取词，数值显示关系值本身，
# 颜色跟词走（只有“敌对”标红）——对你的友好度用 InformationProjection.relation_value（玩家对各国），
# 国与国关系用 nation_relation_value（DiplomacyRules 阈值），取色都用 relation_ink（#1407）。
# 贸易收益是指数，与王宫势力板同口径不写“金币”（主导 11-16）。
class_name GuildNationCard
extends RefCounted


static func spec(info: NationalInfo) -> InfoCardSpec:
	var card: Dictionary = info.card()
	var nation: int = card["nation_id"]
	var profit: int = card["profit"]
	var friendship: TextRef = InformationProjection.relation_value(info.friendship)
	var spec_card: InfoCardSpec = InfoCardSpec.card(
		TextRef.ui("guild.info.title", [CombatText.nation(nation)]), LodgePortInfoFlow.flag(nation)
	)
	spec_card.pairs(
		[
			[TextRef.ui("guild.info.profit"), TextRef.ui("guild.info.profit_value", [profit])],
			[
				TextRef.ui("guild.info.friendship"),
				friendship,
				InformationProjection.relation_ink(friendship) >= 0
			]
		]
	)
	var rows: Array[Dictionary] = []
	var relations: Array = card["relations"]
	for row: Dictionary in relations:
		var other: int = row["nation"]
		var shown: int = row["value"]
		var value: TextRef = relation(shown)
		var tags: Array[TextRef] = []
		if row["allied"]:
			tags.append(TextRef.ui("guild.info.allied"))
		if row["blockaded"]:
			tags.append(TextRef.ui("guild.info.blockaded"))
		rows.append(
			{
				"icon": LodgePortInfoFlow.flag(other),
				"name": CombatText.nation(other),
				"value": value,
				"warn": InformationProjection.relation_ink(value) >= 0,
				"tags": tags
			}
		)
	spec_card.rule().table(rows)
	return spec_card


## 卡上缓存的显示值（原版渲染口径：关系减 RELATION_OFFSET）还原成关系值本身，再按外交规则分档取词。
static func relation(shown: int) -> TextRef:
	return InformationProjection.nation_relation_value(shown + NationalInfo.RELATION_OFFSET)
