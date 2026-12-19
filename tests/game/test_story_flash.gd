# 验收：无（RC-399 用户 11-26 定 B：剧情下一站只在目标变化时闪现约 4 秒后收起，会话内记录，不进存档）
# 同一目标键只闪一次；对白菜单设施开着时等着，能看见目标条时补弹；读档（状态换实例）后再闪一次。
extends GutTest


func _state() -> GameState:
	return GameState.from_dict(SyntheticData.state_dict())


func test_same_key_flashes_once_then_collapses() -> void:
	var flash: StoryFlash = StoryFlash.new()
	var state: GameState = _state()
	flash.free = true
	assert_true(flash.show_story(state, "a", 1000), "新目标弹出")
	assert_true(flash.showing(2000))
	assert_false(flash.stale(4999), "还没到点")
	assert_true(flash.stale(5000), "到点要重取一次目标条收起")
	assert_false(flash.show_story(state, "a", 5000), "到点收起")
	assert_false(flash.stale(6000), "收起后不再要求刷新")
	assert_false(flash.show_story(state, "a", 9000), "同一目标不再弹（名声数值变化不改键）")


func test_waits_while_busy_and_flashes_when_free() -> void:
	var flash: StoryFlash = StoryFlash.new()
	var state: GameState = _state()
	flash.free = false
	assert_false(flash.show_story(state, "a", 0), "对白、菜单、设施开着时不弹")
	assert_false(flash.stale(100), "还不能弹，不要求刷新")
	flash.free = true
	assert_true(flash.stale(200), "能看见目标条了，要求补弹")
	assert_true(flash.show_story(state, "a", 200), "补弹")
	assert_true(flash.show_story(state, "b", 1000), "目标变了再弹")
	assert_false(flash.show_story(state, "", 1500), "没有剧情下一站就不弹")
	assert_false(flash.show_story(state, "b", 1600), "回到同一目标不再弹")


func test_new_state_instance_flashes_again() -> void:
	var flash: StoryFlash = StoryFlash.new()
	flash.free = true
	var first: GameState = _state()
	assert_true(flash.show_story(first, "a", 0))
	assert_false(flash.show_story(first, "a", 5000))
	var loaded: GameState = _state()
	assert_true(flash.show_story(loaded, "a", 6000), "读档后首次进场景再闪一次")
	assert_false(flash.show_story(loaded, "a", 11000))


## RC-399 海上闪现：海上没有目标条，出港当帧换了目标也不弹；回到港内看得见目标条时补弹一次。
func test_sea_waits_and_flashes_back_in_port() -> void:
	assert_true(StoryFlash.can_show(true, false, false), "港内目标条看得见、没有菜单：可弹")
	assert_false(StoryFlash.can_show(true, true, false), "海上不弹")
	assert_false(StoryFlash.can_show(true, false, true), "对白菜单设施开着不弹")
	assert_false(StoryFlash.can_show(false, false, false), "目标条看不见不弹")
	var flash: StoryFlash = StoryFlash.new()
	var state: GameState = _state()
	flash.free = StoryFlash.can_show(true, false, false)
	assert_true(flash.show_story(state, "sail", 0), "港内：出航目标")
	assert_false(flash.show_story(state, "sail", 5000))
	flash.free = StoryFlash.can_show(true, true, false)
	assert_false(flash.show_story(state, "sail3", 6000), "出港当帧目标变了，但在海上不弹")
	assert_false(flash.stale(7000), "海上不要求刷新")
	flash.free = StoryFlash.can_show(true, false, false)
	assert_true(flash.stale(90000), "回港看得见目标条：要求补弹")
	assert_true(flash.show_story(state, "sail3", 90000), "回港补弹")
	assert_false(flash.show_story(state, "sail3", 95000), "补弹一次后收起")


func test_pinned_goal_outlives_timer_and_clears_pending_refresh() -> void:
	var flash: StoryFlash = StoryFlash.new()
	var state: GameState = _state()
	flash.free = true
	assert_true(flash.show_story(state, "before", 0))
	assert_true(flash.show_story(state, "scout", 1000, true))
	assert_false(flash.stale(5000))
	assert_true(flash.show_story(state, "scout", 9000, true))
	assert_true(flash.show_story(state, "after", 10000))
	assert_false(flash.show_story(state, "after", 14000))
