# 验收：无（RC-365，线 3 11-23 核定里斯本教会菲利普主教一段的说话人）
# SNR1 里斯本教会：主教每句都走窗口 0、原版不画头像，只有两句带〔菲利普主教〕署名；
# 其余 14 句主教台词按逐句换人表挂“菲利普主教”名牌，不画立绘；主角与恩里克神父的句子照原版。
extends GutTest

const OVERRIDES: String = "res://content/story/speaker_overrides.json"
const SNR1: String = "dos-zh:SNR1.MES:byte:"
const BISHOP: String = "story:speaker.bishop_philip"
const BISHOP_LINES: Array[String] = [
	"00001F7F",
	"00001FAA",
	"00001FF6",
	"0000201D",
	"000020AA",
	"000020EA",
	"0000213A",
	"0000217A",
	"0000219B",
	"000021DA",
	"00002205",
	"00002240",
	"0000226D",
	"00002296",
]


func _tables() -> StageTables:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OVERRIDES))
	var tables: StageTables = StageTables.new()
	if parsed is Dictionary:
		var document: Dictionary = parsed
		tables.overrides = document["lines"]
	return tables


func test_bishop_lines_name_philip() -> void:
	var tables: StageTables = _tables()
	for offset: String in BISHOP_LINES:
		var row: Dictionary = tables.override(SNR1 + offset)
		assert_eq(str(row.get("name", "")), BISHOP, offset)
		assert_true(row.get("face") == null, "%s 不改画头像" % offset)


func test_signed_hero_and_enrique_lines_stay_original() -> void:
	var tables: StageTables = _tables()
	# 1F24、20FB 原版自带署名；1F5A、2123、2153 是主角；2222 是恩里克神父（原版画头像）。
	for own: String in ["00001F24", "000020FB", "00001F5A", "00002123", "00002153", "00002222"]:
		assert_true(tables.override(SNR1 + own).is_empty(), "%s 照原版" % own)


func test_name_key_exists_in_both_locales() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	var ref: TextRef = TextRef.of(StringName(BISHOP))
	assert_eq(text.plain(ref), "菲利普主教", "简体照原版署名")
	var hant: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://content/text/story_modern/zh_hant.json")
	)
	assert_true(hant is Dictionary)
	if hant is Dictionary:
		var document: Dictionary = hant
		var entries: Dictionary = document.get("entries", {})
		var row: Dictionary = entries.get(BISHOP, {})
		assert_eq(str(row.get("text", "")), "菲利普主教", "繁体照原版署名")
