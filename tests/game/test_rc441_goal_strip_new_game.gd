# 验收：无（RC-441 回归：已显示若昂目标后回标题，再新开卡塔丽娜、恩斯特，首帧及之后各帧都不划线上一局目标）
# 目标条（GoalStrip）判断“目标换了”只比自己记着的上一行；换了局（GameState 实例变了）或读档后第一次刷新
# 按 quiet 处理，不演旧目标划线；同一局里目标真变了照旧划线（A2 城市 19 帧）。
extends UiWalkTest


## 照生产路径：回标题走 GameSession.reset_title（新建标题模板态）并切到标题阶段，标题阶段刷一次 HUD；
## 新开一局在同一个模板态实例上改主角、NewGameFlow.commit，再切港内阶段（RC21 实机复现步骤）。
func _title_then_new_game(hero_index: int) -> void:
	assert_true(session.reset_title(), "回标题")
	GameFlow.change(session, GameFlow.Phase.TITLE)
	main.presentation._update_hud()
	gut.p("RC441 标题阶段目标条：%s" % main.presentation.hud.goal_strip.text.text)
	var hero: Dictionary = data.selectable_heroes()[hero_index]
	var hero_id: int = hero["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	var committed: FlowResult = NewGameFlow.commit(session)
	assert_eq(committed.value, 1, "新开局提交成功")
	GameFlow.change(session, GameFlow.Phase.PORT)
	main.presentation._update_hud()


func _assert_no_old_goal(old_goal: String, frames: int) -> void:
	var strip: GoalStrip = main.presentation.hud.goal_strip
	for frame: int in frames:
		assert_false(strip.updating(), "第 %d 帧不演旧目标划线" % frame)
		assert_false(strip.old.visible, "第 %d 帧上行不出现旧目标" % frame)
		assert_false(strip.old.text.contains(old_goal), "第 %d 帧旧目标行不含上一局目标" % frame)
		await get_tree().process_frame


func test_title_then_new_game_does_not_strike_previous_goal() -> void:
	if not ready_to_walk():
		return
	var strip: GoalStrip = main.presentation.hud.goal_strip
	if not strip.paper():
		pending("缺 goal.strip 切图：只有羊皮纸条演旧目标划线")
		return
	main.presentation._update_hud()
	var first: String = strip.text.text
	assert_false(first.is_empty(), "第一局（若昂）进港后目标条已显示")
	for hero_index: int in [1, 3]:
		await _title_then_new_game(hero_index)
		var shown: String = strip.text.text
		gut.p("RC441 新局 %d 目标条：%s" % [hero_index, shown])
		assert_false(shown.is_empty(), "新一局开局有目标")
		assert_ne(shown, first, "与若昂开局目标不同（否则测不到划线）")
		await _assert_no_old_goal(first, 30)


func test_same_game_goal_change_still_strikes() -> void:
	if not ready_to_walk():
		return
	var hud: GameHud = main.presentation.hud
	var strip: GoalStrip = hud.goal_strip
	if not strip.paper():
		pending("缺 goal.strip 切图：只有羊皮纸条演旧目标划线")
		return
	var label: Callable = func(ref: TextRef) -> String: return String(ref.id)
	var owner: int = session.ctx.state.get_instance_id()
	hud.set_goal(label, TextRef.ui("goal.story.joao.father"), false, false, null, false, owner)
	hud.set_goal(label, TextRef.ui("goal.story.joao.trial"), false, false, null, false, owner)
	assert_true(strip.updating(), "同一局目标变了照旧划线")
	assert_eq(strip.old.text, strip.tag.text + "ui:goal.story.joao.father")
	# 换了状态实例（读档或新开一局）：即使文字不同也不划线。
	var other: GameState = GameState.from_dict(session.ctx.state.to_dict())
	var label_other: TextRef = TextRef.ui("goal.story.joao.father")
	hud.set_goal(label, label_other, false, false, null, false, other.get_instance_id())
	assert_false(strip.updating(), "换了状态实例不划线")
	assert_eq(strip.text.text, "ui:goal.story.joao.father")


## 主导 12-02：同一局海战结束回到海上、目标变化时仍要划线——海上阶段与海战事件不算换局（owner 不变）。
func test_battle_return_keeps_owner_and_strikes_changed_goal() -> void:
	if not ready_to_walk():
		return
	var hud: GameHud = main.presentation.hud
	var strip: GoalStrip = hud.goal_strip
	if not strip.paper():
		pending("缺 goal.strip 切图：只有羊皮纸条演旧目标划线")
		return
	main.presentation._update_hud()
	var owner: int = hud._goal_owner
	assert_ne(owner, 0, "港内刷新带了 owner")
	session.ctx.state.world.current_port_id = -1
	GameFlow.change(session, GameFlow.Phase.SEA)
	session.events.emit(&"combat.finished", {})
	for frame: int in 3:
		await get_tree().process_frame
	main.presentation._update_hud()
	assert_eq(hud._goal_owner, owner, "出海、海战结束回到海上不算换局")
	var label: Callable = func(ref: TextRef) -> String: return String(ref.id)
	hud.set_goal(label, TextRef.ui("goal.story.joao.father"), false, false, null, false, owner)
	hud.set_goal(label, TextRef.ui("goal.story.joao.trial"), false, false, null, false, owner)
	assert_true(strip.updating(), "同一局目标变了照旧划线")
