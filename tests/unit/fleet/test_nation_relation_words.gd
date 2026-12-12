# 验收：无（用户 11-16 定：国与国关系按 DiplomacyRules 分档取词，数值是关系值本身）
extends GutTest


func _word(relation: int) -> StringName:
	return InformationProjection.nation_relation_value(relation).id


func test_words_follow_diplomacy_thresholds() -> void:
	assert_eq(_word(35), &"ui:info.relation_hostile")
	assert_eq(_word(40), &"ui:info.relation_hostile")
	assert_eq(_word(41), &"ui:info.relation_neutral_value")
	assert_eq(_word(59), &"ui:info.relation_neutral_value")
	assert_eq(_word(60), &"ui:info.relation_friendly")
	assert_eq(_word(0), &"ui:info.relation_hostile")


func test_number_is_relation_itself() -> void:
	assert_eq(InformationProjection.nation_relation_value(65).args, [65])
	assert_eq(InformationProjection.nation_relation_value(50).args, [50])
	assert_eq(InformationProjection.nation_relation_value(35).args, [35])


func test_words_and_privateer_classes_share_thresholds() -> void:
	for relation: int in [0, 35, 40, 41, 59, 60, 100]:
		var category: int = DiplomacyRules.classify(true, relation, false, false, false)
		var word: StringName = _word(relation)
		if category == 2:
			assert_eq(word, &"ui:info.relation_hostile", "关系 %d 规则按敌对" % relation)
		elif category == 5:
			assert_eq(word, &"ui:info.relation_friendly", "关系 %d 规则按友好" % relation)
		else:
			assert_eq(word, &"ui:info.relation_neutral_value", "关系 %d 规则居中" % relation)
