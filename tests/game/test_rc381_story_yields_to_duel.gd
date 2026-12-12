# 验收：无（RC-381 P0：公爵府剧情转单挑卡在全屏插画；RC-382：造船厂剧情立绘、暗幕、跳过盖住单挑）
# 现象：剧情 E8 开打后单挑其实在等输入，但剧情演出层（层 8）整段不收，把牌桌（层 6）盖住。
# 真实 main、真实导演与 D8E 的 A 级描述（刺客拦路插画），剧情里打一场真实甲板单挑：
# 开打后剧情层的插画、立绘、暗幕、跳过都不在画面上，Esc、右键不触发跳过；打完剧情未完再放回来。
extends UiWalkTest

const KEYS: Array[String] = [
	"dos-zh:SNR1.DAT:event:000009CD",
	"dos-zh:SNR1.DAT:event:00000D8E",
	"dos-zh:SNR1.DAT:event:000031AD",
	"dos-zh:SNR2.DAT:event:00002854",
	"dos-zh:SNR3.DAT:event:0000003A",
]
const DUKE: String = "dos-zh:SNR1.DAT:event:00000D8E"
const T_ASSASSIN: String = "dos-zh:SNR1.MES:byte:00003F7C"
const T_ROCK: String = "dos-zh:SNR1.MES:byte:00003FEA"
const T_AFTER: String = "dos-zh:SNR1.MES:byte:00004050"
const ASSASSIN: int = 60

var _done: bool = false
var _result: FlowResult
var _time_scale: float = 1.0


func before_each() -> void:
	_time_scale = Engine.time_scale
	await super.before_each()


func after_each() -> void:
	Engine.time_scale = _time_scale
	_gut_layer(true)
	await super.after_each()


func _gut_layer(shown: bool) -> void:
	var layer: CanvasLayer = get_tree().root.get_node_or_null(^"GutRunner/GutLayer") as CanvasLayer
	if layer != null:
		layer.visible = shown


func _event(type: StringName, payload: Dictionary = {}) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = payload
	return event


## 剧情演出层还画在画面上的东西（空为整层让出）。
func _showing(overlay: StoryOverlay) -> Array[String]:
	var result: Array[String] = []
	if overlay._illustration.is_visible_in_tree() and overlay._illustration.modulate.a > 0.0:
		result.append("插画")
	for stand: StringName in overlay._stands:
		if overlay._stands[stand].is_visible_in_tree():
			result.append("立绘 " + String(stand))
	if overlay._solo.is_visible_in_tree():
		result.append("单人立绘")
	if overlay._dim.is_visible_in_tree() and overlay._dim.color.a > 0.0:
		result.append("暗幕")
	if overlay._skip.is_visible_in_tree():
		result.append("跳过")
	return result


func _run() -> void:
	var steps: Array = [
		["c0", {"presentation": 1}],
		["cc", {"value": 87}],
		["c8", {"text_id": T_ASSASSIN}],
		["c7", {}],
		["c0", {"presentation": 2}],
		["cc", {"value": 31}],
		["c8", {"text_id": T_ROCK}],
		["c7", {}],
		["e8", {"scenario": ASSASSIN}],
		["c8", {"text_id": T_AFTER}],
		["c7", {}],
	]
	var nodes: Dictionary = {}
	for index: int in steps.size():
		var step: Array = steps[index]
		var successors: Array = [] if index + 1 == steps.size() else ["n%d" % (index + 1)]
		nodes["n%d" % index] = {
			"op": "native", "command": step[0], "args": step[1], "successors": successors
		}
	_done = false
	var runner: EventRunner = EventRunner.new()
	runner.text_service = main.ui.text_service
	_result = await runner.run(
		session.ctx,
		{"nodes": nodes},
		{"id": DUKE, "scope": "personal", "start": "n0", "chapter": 1, "section": 2}
	)
	_done = true


func _press_escape() -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = pressed
		get_viewport().push_input(key)
		await get_tree().process_frame


func _play(skip: bool) -> void:
	session.deck_tutorial = false
	session.phase = GameFlow.Phase.PORT
	(session.ctx.services.combat as CombatService).duel_rules = CombatService.DUEL_DECK
	var overlay: StoryOverlay = main.story.presenter as StoryOverlay
	main.text_box.speed = 0
	_gut_layer(false)
	Engine.time_scale = 8.0
	_run()
	var label: String = "跳过" if skip else "逐页"
	var covered: Array[String] = []
	var asked: int = 0
	var shuffled: bool = false
	var checked: bool = false
	var restored: bool = false
	for frame: int in 20000:
		await get_tree().process_frame
		if _done:
			break
		if main.text_box.active:
			if asked > 0 and not restored:
				restored = true
				assert_true(overlay._dim.is_visible_in_tree(), "%s：打完剧情层放回来" % label)
				assert_true(overlay._skip.is_visible_in_tree(), "%s：跳过钮放回来" % label)
			if skip and not main.story.skipping:
				assert_true(await RealInput.click_control(get_tree(), overlay._skip), "点跳过")
				continue
			main.text_box.tick(0.0)
			main.text_box.advance()
			continue
		var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
		if view == null or view.deck == null:
			continue
		for part: String in _showing(overlay):
			if not covered.has(part):
				covered.append(part)
		var board: HdDuelDeckBoard = view.deck
		if board.deal_waiting and board.pool.waiting:
			# 开局亮牌：点屏幕中央（整副牌处）洗牌。
			await RealInput.click(
				get_tree(), get_viewport(), get_viewport().get_visible_rect().get_center()
			)
			shuffled = not board.deal_waiting
			assert_true(shuffled, "%s：真实点击洗牌" % label)
			if not shuffled:
				board.start_shuffle()
		elif board.waiting and not board.paused:
			if not checked:
				checked = true
				var before: bool = main.story.skipping
				await _press_escape()
				assert_eq(main.story.skipping, before, "%s：单挑中 Esc 不改剧情跳过" % label)
				main.story.request_skip()
				assert_eq(main.story.skipping, before, "%s：单挑中不受理剧情跳过" % label)
				continue
			asked += 1
			var spec: DeckDuelSpec = board.get(&"_spec")
			var action: int = maxi(0, spec.actions.find(DeckDuelSide.FORWARD))
			if spec.finished != 2:
				action = 0
			else:
				for card: HdDuelDeckCard in board.hand.cards:
					if not card.locked and not card.far and card.action >= 0:
						action = card.action
						break
			board.call(&"_answer", DeckDuelSpec.PLAY, action)
	Engine.time_scale = _time_scale
	assert_gt(asked, 0, "%s：单挑出现过、等过出牌" % label)
	assert_eq(covered, [] as Array[String], "%s：单挑期间剧情层不盖画面" % label)
	assert_true(_done, "%s：打完剧情走完" % label)
	if not skip:
		assert_true(restored, "%s：打完还有下一句" % label)


func test_duel_inside_story_is_visible_page_by_page() -> void:
	if ready_to_walk():
		await _play(false)


func test_duel_inside_story_is_visible_after_skip() -> void:
	if ready_to_walk():
		await _play(true)


## 五处 E8 剧情都用真实描述开演：单挑让出、打完放回；接舷单挑叠在海战里，全部打完才放回；剧情结束不残留。
func test_every_e8_event_yields_and_restores() -> void:
	if not ready_to_walk():
		return
	var overlay: StoryOverlay = main.story.presenter as StoryOverlay
	for key: String in KEYS:
		main.story.on_event(_event(&"story.event_started", {"entry": key}))
		overlay.show_portrait(1, 87)
		overlay.show_illustration(&"story:xa1_2", &"cut", 0.0)
		overlay._dim.color.a = 0.5
		assert_false(_showing(overlay).is_empty(), "%s：开打前剧情层在" % key)
		main.story.on_event(_event(&"combat.duel_started"))
		assert_eq(_showing(overlay), [] as Array[String], "%s：单挑让出" % key)
		main.story.on_event(_event(&"combat.duel_ended"))
		assert_false(_showing(overlay).is_empty(), "%s：打完放回" % key)
		main.story.on_event(_event(&"combat.started"))
		main.story.on_event(_event(&"combat.duel_started"))
		main.story.on_event(_event(&"combat.duel_ended"))
		assert_eq(_showing(overlay), [] as Array[String], "%s：接舷单挑完、海战还在，仍让出" % key)
		main.story.on_event(_event(&"combat.ended"))
		assert_false(_showing(overlay).is_empty(), "%s：海战完放回" % key)
		main.story.on_event(_event(&"combat.duel_started"))
		main.story.on_event(_event(&"story.event_finished"))
		assert_false(overlay._skip.is_visible_in_tree(), "%s：单挑中被收掉的剧情不残留跳过钮" % key)
		main.story.on_event(_event(&"story.event_started", {"entry": key}))
		overlay.show_illustration(&"story:xa1_2", &"cut", 0.0)
		assert_false(_showing(overlay).is_empty(), "%s：下一次剧情照常出现" % key)
		main.story.on_event(_event(&"story.event_finished"))
		overlay.finish_transitions()


## 剧情之外的战斗不动剧情层；战斗中触发的剧情（海战前后的钩子）照常出现，后到的收场事件不让计数变负。
func test_fights_outside_story_do_not_matter() -> void:
	if not ready_to_walk():
		return
	var overlay: StoryOverlay = main.story.presenter as StoryOverlay
	main.story.on_event(_event(&"combat.started"))
	main.story.on_event(_event(&"story.event_started", {"entry": DUKE}))
	overlay.show_illustration(&"story:xa1_2", &"cut", 0.0)
	assert_false(_showing(overlay).is_empty(), "战斗中触发的剧情看得见")
	main.story.on_event(_event(&"combat.ended"))
	assert_false(_showing(overlay).is_empty())
	main.story.on_event(_event(&"combat.duel_started"))
	assert_eq(_showing(overlay), [] as Array[String], "之后开打仍让出")
	main.story.on_event(_event(&"story.event_finished"))
	overlay.finish_transitions()
