# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：DEC-STORY-MODERN（C 级用标准对话框加立绘）；docs/story/presentation-tiers.md 1.3、第 4 节；审计 STORY-22。
# 有 A 级描述的事件为 A；C 级清单里的为 C；其余为 B。C 级与 B 级同一版式，但不压暗、说话人不轻推。
extends GutTest


func test_director_tiers_events_by_description_and_c_list() -> void:
	var director: StoryDirector = StoryDirector.new()
	add_child_autofree(director)
	assert_eq(director.tier_of("SNR1:00000032", true), StoryPresenterBase.TIER_A, "有描述为 A")
	assert_eq(director.tier_of("SNR0:00000433", false), StoryPresenterBase.TIER_C, "商会委托为 C")
	assert_eq(director.tier_of("SNR1:00000032", false), StoryPresenterBase.TIER_B, "不在 C 级清单为 B")
	var missing: StoryDirector = StoryDirector.new()
	add_child_autofree(missing)
	missing.tier_c_path = "user://nk2_no_tier_c.json"
	assert_eq(missing.tier_of("SNR0:00000433", false), StoryPresenterBase.TIER_B, "清单缺失时按 B")


func test_overlay_c_tier_keeps_scene_undimmed() -> void:
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	add_child_autofree(overlay)
	overlay.begin_event("dos-zh:SNR0.DAT:event:00000433", StoryPresenterBase.TIER_B, false)
	assert_almost_eq(overlay._dim.color.a, StoryOverlay.B_DIM, 0.001, "B 级压暗")
	overlay.end_event()
	overlay.begin_event("dos-zh:SNR0.DAT:event:00000433", StoryPresenterBase.TIER_C, false)
	assert_almost_eq(overlay._dim.color.a, 0.0, 0.001, "C 级不压暗")
	assert_false(overlay._skip.visible, "C 级不能跳过")
	overlay.end_event()
