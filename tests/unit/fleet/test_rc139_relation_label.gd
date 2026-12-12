# 验收：无（RC-139 / DEC-MODERNIZE：主公情报各国关系数值前加状态词；用户 11-16 改按规则分档，数值为友好度本身）
extends GutTest


func _word(relation: int) -> TextRef:
	return InformationProjection.relation_value(relation)


func test_below_safe_gate_reads_hostile() -> void:
	assert_eq(_word(19).id, &"ui:info.relation_hostile")
	assert_eq(_word(19).args, [19])
	assert_eq(_word(HostileEntryRules.SAFE_RELATION - 1).id, &"ui:info.relation_hostile")


func test_safe_gate_to_join_reads_neutral() -> void:
	assert_eq(_word(HostileEntryRules.SAFE_RELATION).id, &"ui:info.relation_neutral_value")
	assert_eq(_word(90).args, [90])
	assert_eq(_word(HostileEntryRules.JOIN_RELATION).id, &"ui:info.relation_neutral_value")


func test_above_join_reads_friendly() -> void:
	assert_eq(_word(HostileEntryRules.JOIN_RELATION + 1).id, &"ui:info.relation_friendly")
	assert_eq(_word(136).args, [136])


## 用户 11-16：颜色跟词走，只有“敌对”标红（79 红，80、99 不红）；国与国同一个取色函数（40 红，41 不红）。
func test_only_hostile_word_is_red() -> void:
	var red: int = InformationProjection.HOSTILE_INK
	assert_eq(InformationProjection.relation_ink(_word(79)), red, "79 敌对标红")
	assert_eq(InformationProjection.relation_ink(_word(80)), -1, "80 中立不红")
	assert_eq(InformationProjection.relation_ink(_word(99)), -1, "99 中立不红")
	assert_eq(InformationProjection.relation_ink(_word(150)), -1, "友好不红")
	var nation_40: TextRef = InformationProjection.nation_relation_value(40)
	var nation_41: TextRef = InformationProjection.nation_relation_value(41)
	assert_eq(InformationProjection.relation_ink(nation_40), red, "国与国 40 敌对标红")
	assert_eq(InformationProjection.relation_ink(nation_41), -1, "国与国 41 中立不红")
