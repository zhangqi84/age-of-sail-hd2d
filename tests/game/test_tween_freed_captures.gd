# 需求：单挑甲板读招界面、海战特效   验收：无（主导 11-15 复验队列高负载下偶发“Lambda capture at index 0 was freed”）
# 出处：补间挂在牌堆或特效播放器上、回调却捕获单张牌、炮弹、特效精灵；这些节点先被释放（重新摊牌、画面收起）时，
# 补间还在跑，引擎报错并让无关的 PR 复验失败。改为补间挂在被捕获的节点上，节点释放时补间随之停。
# GUT 把引擎报错记为失败，所以这里只要“提前释放后等几帧不报错”。
extends GutTest

const DECK: Array = ["thrust", "thrust", "slash", "slash", "cleave", "kick", "parry", "dodge"]


func _pool() -> HdDuelDeckPool:
	var pool: HdDuelDeckPool = HdDuelDeckPool.new()
	add_child_autofree(pool)
	pool.set_frame(Vector2.ZERO, 1.0)
	pool.show()
	pool.show_deck(DECK, DeckDuelCatalog.load_default(), "")
	return pool


## 发牌途中重新摊牌（跳过教学、正式单挑重摊会这样）：旧牌被释放，飞行中的补间不能再回调旧牌。
func test_redeal_mid_flight_does_not_touch_freed_cards() -> void:
	var pool: HdDuelDeckPool = _pool()
	await get_tree().process_frame
	var spot: Callable = func(serial: int) -> Vector2: return Vector2(200 + serial * 40, 800)
	var sizes: Array[Vector2] = [Vector2(80, 120), Vector2(120, 180)]
	var dealing: Callable = func() -> void:
		await pool.deal(DECK.size(), spot, spot, sizes, func(_to_player: bool) -> void: pass)
	dealing.call()
	await get_tree().create_timer(0.1).timeout
	var old: Array[HdDuelDeckCard] = pool.cards.duplicate()
	pool.show_deck(DECK, DeckDuelCatalog.load_default(), "")
	for frame: int in 40:
		await get_tree().process_frame
	for card: HdDuelDeckCard in old:
		assert_false(is_instance_valid(card), "旧牌已释放")
	assert_eq(pool.cards.size(), DECK.size(), "新的一副摊好")


func _battle() -> Hd2dBattleView:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	host.speed = 1.0
	var message: GameEvent = GameEvent.new()
	message.type = &"combat.started"
	host.on_event(message)
	return host.battle as Hd2dBattleView


## 海战一次性序列帧：播放途中精灵先被释放（画面收起），补间不再回调它。
func test_battle_fx_sprite_freed_mid_play() -> void:
	var view: Hd2dBattleView = _battle()
	await view.drain_events()
	var sprite: Sprite3D = view.fx._spawn("hit_debris", Vector3.ZERO, 1.0, 0.5)
	await get_tree().process_frame
	sprite.free()
	for frame: int in 20:
		await get_tree().process_frame
	assert_false(is_instance_valid(sprite))
