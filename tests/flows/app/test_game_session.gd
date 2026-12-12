# 需求：REQ-M11-APP   验收：ACC-M11-APP
extends GutTest


func test_title_reset_preserves_rng_but_rebuilds_state_and_owners() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	if not session.reset_title():
		fail_test("基线重建失败")
		return
	var old: FlowContext = session.ctx
	var money: int = old.state.player.money
	old.state.player.money = 1
	old.state.settings.mouse_speed = 4
	old.rng.main.roll(101, &"test")
	var seed: int = old.rng.main.seed_state
	if not session.reset_title():
		fail_test("基线重建失败")
		return
	assert_eq(session.ctx.state.player.money, money)
	assert_eq(session.ctx.rng.main.seed_state, seed)
	assert_ne(session.ctx.services, old.services)
	assert_same(old.state, session.ctx.state, "旧上下文必须识别状态替换，阻止旧 owner 继续写")
	assert_false(old.services.calendar.owns(old))


func test_load_adopts_saved_rng_and_keeps_interaction() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var interaction: ScriptedInteraction = ScriptedInteraction.new([], fail_test)
	var session: GameSession = GameSession.new(data, interaction, EventBus.new())
	if not session.reset_title():
		fail_test("基线重建失败")
		return
	var saved: GameState = session.ctx.state.duplicate_state()
	saved.rng.main.seed_state = 123
	assert_true(session.adopt(saved))
	assert_same(session.interaction, interaction)
	assert_eq(session.ctx.rng.main.seed_state, 123)
