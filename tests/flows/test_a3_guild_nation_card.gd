# 验收：无（A3 ④ 会-07 国家情报卡，定稿帧 07：本国国旗、贸易收益、对你的友好度、各国关系表与同盟／封锁纸签）
# 不列这一国自己；用户 11-16 定：友好度按玩家对各国分档（<80 敌对、>100 友好），国与国按 DiplomacyRules（≤40 敌对、≥60 友好），
# 数值是关系值本身，只有“敌对”标红（#1407）。
extends GutTest


func _info() -> NationalInfo:
	var info: NationalInfo = NationalInfo.new()
	info.nation_id = 0
	info.profit = 86200
	info.friendship = 130
	info.relations = [0, 65, 10, 50, 45, 60]
	info.allied = [false, false, false, false, true, false]
	info.blockaded = [false, false, false, true, false, false]
	return info


func test_card_head_and_pairs() -> void:
	var card: InfoCardSpec = GuildNationCard.spec(_info())
	assert_eq(card.crest, &"flag.portugal", "本国国旗")
	assert_eq(card.title.id, TextRef.ui("guild.info.title").id)
	var pairs: Array = card.sections[0]["rows"]
	var profit: Array = pairs[0]
	var profit_value: TextRef = profit[1]
	assert_eq(profit_value.args, [86200], "贸易收益")
	assert_eq(profit_value.id, TextRef.ui("guild.info.profit_value").id, "指数，不写金币")
	var friendship: Array = pairs[1]
	var word: TextRef = friendship[1]
	assert_eq(word.id, TextRef.ui("info.relation_friendly").id, "130 高于入籍起点 100 为友好")
	assert_eq(word.args, [130])
	var warn: bool = friendship[2]
	assert_false(warn, "友好不着红")


func test_relation_rows_skip_self_and_carry_tags() -> void:
	var card: InfoCardSpec = GuildNationCard.spec(_info())
	var rows: Array = card.sections[2]["rows"]
	assert_eq(rows.size(), 5, "不列本国")
	var spain: Dictionary = rows[0]
	var spain_flag: StringName = spain["icon"]
	assert_eq(spain_flag, &"flag.spain")
	var value: TextRef = spain["value"]
	assert_eq(value.id, TextRef.ui("info.relation_friendly").id, "65 ≥60 友好")
	assert_eq(value.args, [65], "数值是关系值本身")
	var spain_warn: bool = spain["warn"]
	assert_false(spain_warn)
	var second: Dictionary = rows[1]
	var hostile: TextRef = second["value"]
	assert_eq(hostile.id, TextRef.ui("info.relation_hostile").id, "10 ≤40 敌对")
	assert_eq(hostile.args, [10])
	var second_warn: bool = second["warn"]
	assert_true(second_warn, "敌对红字")
	var third: Dictionary = rows[2]
	var neutral: TextRef = third["value"]
	assert_eq(neutral.id, TextRef.ui("info.relation_neutral_value").id, "50 居中为中立")
	var third_warn: bool = third["warn"]
	assert_false(third_warn, "中立不红")
	var england: Dictionary = rows[2]
	var england_tags: Array = england["tags"]
	assert_eq(england_tags.size(), 1, "封锁纸签")
	var italy: Dictionary = rows[3]
	var italy_tags: Array = italy["tags"]
	var italy_tag: TextRef = italy_tags[0]
	assert_eq(italy_tag.id, TextRef.ui("guild.info.allied").id, "同盟纸签")


func test_hostile_friendship_is_red() -> void:
	var info: NationalInfo = _info()
	info.friendship = 70
	var pairs: Array = GuildNationCard.spec(info).sections[0]["rows"]
	var friendship: Array = pairs[1]
	var word: TextRef = friendship[1]
	assert_eq(word.id, TextRef.ui("info.relation_hostile").id)
	assert_eq(word.args, [70])
	var warn: bool = friendship[2]
	assert_true(warn, "70 低于 80 敌对红字")
