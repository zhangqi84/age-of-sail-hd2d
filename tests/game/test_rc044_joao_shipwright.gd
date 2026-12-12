# 验收：无（RC-044 若昂部分，线 3 11-21 核定里斯本造船厂一段的说话人）
# SNR1 若昂造船厂：原版不画头像的 7 句是造船厂工匠说的，按逐句换人表挂设施称呼名牌“工匠”，
# 不画立绘；洛克（原版画洛克头像）与若昂自己的句子不在表里，照原版。
extends GutTest

const OVERRIDES: String = "res://content/story/speaker_overrides.json"
const SNR1: String = "dos-zh:SNR1.MES:byte:"
const SHIPWRIGHT: String = "story:speaker.shipwright"


func test_joao_shipwright_lines_name_the_shipyard_worker() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OVERRIDES))
	assert_true(parsed is Dictionary)
	if not parsed is Dictionary:
		return
	var document: Dictionary = parsed
	var tables: StageTables = StageTables.new()
	tables.overrides = document["lines"]
	for offset: String in [
		"00002488", "000024D0", "00002510", "0000252F", "0000256E", "000025BC", "000025E1"
	]:
		var row: Dictionary = tables.override(SNR1 + offset)
		assert_eq(str(row.get("name", "")), SHIPWRIGHT, offset)
		assert_true(row.get("face") == null, "%s 不改画头像" % offset)
	for own: String in ["0000247B", "000024BF", "000024FF", "0000261A"]:
		assert_true(tables.override(SNR1 + own).is_empty(), "%s 洛克、若昂照原版" % own)
