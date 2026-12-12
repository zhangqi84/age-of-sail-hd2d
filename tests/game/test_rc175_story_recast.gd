# 验收：无（RC-175，用户 11-02 定伦敦王宫召见奥托的两句说话人）
# SNR3 event:00000036：“啊！早呀！”原版旁白窗口不画头像，改由奥托（头像 2）说；“陛下对你寄予厚望啊！”
# 原版画亨利八世（头像 27），改由监督官吉尔伯特（头像 26）说。只换这一句，下一句回到原版的窗口与立绘。
extends GutTest

const MORNING: String = "dos-zh:SNR3.MES:byte:000008F5"
const HOPES: String = "dos-zh:SNR3.MES:byte:00000B51"
const OVERRIDES: String = "res://content/story/speaker_overrides.json"


func _overlay(tier: StringName) -> StoryOverlay:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	add_child_autofree(overlay)
	overlay.configure(ArtResolver.new(), box)
	overlay.cue_label = func(cue: StageCue) -> String:
		var names: Dictionary[int, String] = {2: "奥托", 26: "监督官吉尔伯特", 27: "亨利八世"}
		return names.get(cue.face, "")
	overlay.begin_event("dos-zh:SNR3.DAT:event:00000036", tier, false)
	return overlay


func _portraits(overlay: StoryOverlay) -> Dictionary:
	var shot: Dictionary = overlay.snapshot()
	var portraits: Dictionary = shot["portraits"]
	return portraits


func _at(overlay: StoryOverlay, stand: String) -> int:
	var member: int = _portraits(overlay).get(stand, -1)
	return member


## C4：这两句的改画头像搬到逐句换人表（content/story/speaker_overrides.json），由核心 StageResolver 解析。
func test_table_names_the_two_lines() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OVERRIDES))
	assert_true(parsed is Dictionary)
	if not parsed is Dictionary:
		return
	var document: Dictionary = parsed
	var tables: StageTables = StageTables.new()
	tables.overrides = document["lines"]
	var resolver: StageResolver = StageResolver.new(tables)
	assert_eq(_face(tables.override(MORNING)), 2, "啊！早呀！：奥托")
	assert_eq(_face(tables.override(HOPES)), 26, "寄予厚望：吉尔伯特")
	assert_true(tables.override("dos-zh:SNR3.MES:byte:00000850").get("face") == null, "别的句子照原版")
	assert_not_null(resolver)


static func _face(row: Dictionary) -> int:
	return StageTables._number(row.get("face"))


static func _cue(face: int, source: StringName = StageCue.SOURCE_EVENT) -> StageCue:
	var cue: StageCue = StageCue.new()
	cue.face = face
	cue.source = source
	cue.kind = StageCue.Kind.NARRATION if face < 0 else StageCue.Kind.NAMED
	return cue


func test_solo_layout_swaps_speaker_for_one_line() -> void:
	var overlay: StoryOverlay = _overlay(StoryPresenterBase.TIER_B)
	overlay.select_window(0, [0] as Array[int])
	overlay.apply_cue(_cue(2, StageCue.SOURCE_OVERRIDE))
	assert_eq(_at(overlay, "speaker"), 2, "旁白窗口这句站奥托")
	assert_eq(overlay.text_box.speaker_name, "奥托")
	overlay.apply_cue(_cue(-1, StageCue.SOURCE_NARRATION))
	assert_false(overlay._solo.visible, "下一句回到旁白，不站人")
	assert_eq(overlay.text_box.speaker_name, "")
	overlay.select_window(1, [1] as Array[int])
	overlay.show_portrait(1, 27)
	overlay.apply_cue(_cue(26, StageCue.SOURCE_OVERRIDE))
	assert_eq(_at(overlay, "speaker"), 26, "国王窗口这句站吉尔伯特")
	assert_eq(overlay.text_box.speaker_name, "监督官吉尔伯特")
	overlay.apply_cue(_cue(27))
	assert_eq(_at(overlay, "speaker"), 27, "下一句换回亨利八世")
	assert_eq(overlay.text_box.speaker_name, "亨利八世")


## C4：逐句换人表让这句按旁白显示（无立绘称呼、原版画错又定不了说话人）：收起立绘，下一句恢复。
func test_override_hides_portrait_for_one_line() -> void:
	var overlay: StoryOverlay = _overlay(StoryPresenterBase.TIER_B)
	overlay.select_window(1, [1] as Array[int])
	overlay.show_portrait(1, 27)
	overlay.apply_cue(_cue(27))
	assert_true(overlay._solo.visible)
	overlay.apply_cue(_cue(-1, StageCue.SOURCE_OVERRIDE))
	assert_false(overlay._solo.visible, "这句不站人")
	assert_eq(overlay.text_box.speaker_name, "")
	overlay.apply_cue(_cue(27))
	assert_eq(_at(overlay, "speaker"), 27, "下一句恢复原版立绘")


func test_tier_a_stands_restore_after_line() -> void:
	var overlay: StoryOverlay = _overlay(StoryPresenterBase.TIER_A)
	overlay.select_window(1, [1] as Array[int])
	overlay.show_portrait(1, 27)
	overlay.recast_line(26)
	assert_eq(_at(overlay, "right"), 26, "国王的站位这句换成吉尔伯特")
	overlay.recast_line(-1)
	assert_eq(_at(overlay, "right"), 27, "下一句换回亨利八世")
	overlay.select_window(0, [0, 1] as Array[int])
	overlay.recast_line(2)
	assert_eq(_at(overlay, "center"), 2, "旁白窗口这句奥托站中间")
	overlay.recast_line(-1)
	assert_false(_portraits(overlay).has("center"), "下一句中间不再站人")
	assert_eq(_at(overlay, "right"), 27, "国王仍在原位")
