# 验收：无（RC-044：剧情名牌先只给六位主角，主导 10-30 定丙；其他人等线 3 的说话人名字表）
# 真实内容下，剧情演出层的名牌取名：六位主角的头像号给出各自的名字（主角改过名用改后的），其他头像号不给。
extends UiWalkTest


func test_story_nameplate_names_only_heroes() -> void:
	if not ready_to_walk():
		return
	var overlay: StoryOverlay = main.story.presenter as StoryOverlay
	assert_not_null(overlay)
	if overlay == null:
		return
	var state: GameState = session.ctx.state
	var hero: Person = state.person(state.player.hero_id)
	assert_ne(_name(overlay, hero.portrait_selector), "", "当前主角有名牌")
	hero.custom_first_name = "测试"
	assert_eq(_name(overlay, hero.portrait_selector), "测试", "主角改名后名牌跟着改")
	for other: Dictionary in data.selectable_heroes():
		var other_id: int = other["id"]
		var person: Person = state.person(other_id)
		assert_ne(_name(overlay, person.portrait_selector), "", "六位主角都有名牌")
	assert_eq(_name(overlay, 19), "", "母亲（头像 19）不在主角里，不显示名牌")
	assert_eq(_name(overlay, 33), "", "头像 33 原版给多人用，不显示名牌")


## C4：名牌由核心 StageResolver 解析、main._cue_label 显示（不在说话人表里的事件按头像认人）。
func _name(overlay: StoryOverlay, member: int) -> String:
	var story: StoryService = session.ctx.services.story
	var cue: StageCue = story.stage.story_line(session.ctx.state, data, "", 1, member, "t:x")
	var shown: String = overlay.cue_label.call(cue)
	return shown
