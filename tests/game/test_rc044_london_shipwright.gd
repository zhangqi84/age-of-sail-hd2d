# 验收：无（RC-044，线 3 11-15 核定伦敦造船厂交船一段的说话人）
# SNR3 event:0000004A（伦敦造船厂交船）：原版不画头像的 5 句是造船厂工匠说的，按逐句换人表挂设施称呼名牌“工匠”，
# 不画立绘；奥托自己的两句（原版画奥托头像）不在表里，照原版。
extends GutTest

const OVERRIDES: String = "res://content/story/speaker_overrides.json"
const SNR3: String = "dos-zh:SNR3.MES:byte:"
const SHIPWRIGHT: String = "story:speaker.shipwright"


func test_shipwright_lines_name_the_shipyard_worker() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OVERRIDES))
	assert_true(parsed is Dictionary)
	if not parsed is Dictionary:
		return
	var document: Dictionary = parsed
	var tables: StageTables = StageTables.new()
	tables.overrides = document["lines"]
	for offset: String in ["000011F9", "0000121A", "00001260", "00001287", "000012C2"]:
		var row: Dictionary = tables.override(SNR3 + offset)
		assert_eq(str(row.get("name", "")), SHIPWRIGHT, offset)
		assert_true(row.get("face") == null, "%s 不改画头像" % offset)
	for otto: String in ["0000123D", "000012B2"]:
		assert_true(tables.override(SNR3 + otto).is_empty(), "%s 奥托照原版" % otto)
