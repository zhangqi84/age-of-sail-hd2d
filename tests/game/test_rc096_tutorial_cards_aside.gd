# 需求：RC-096   验收：无（RC29 老水手教学第 4 次交锋垫步被亮牌挡住；用户 12-09 定甲′：挪到两侧、0.85 倍）
# 新手引导停在亮牌讲解的那几手（spec.tutorial.hold），两张牌翻开后挪到屏幕左右两边（主导定丙：固定贴边），
# 人物动作（垫步、重受击）与之后的走位不再被挡。
# 断言：整套引导里每个 hold 手，牌在两边期间逐帧不与两人画面包围盒重叠（当前这一帧实际画出的范围投到屏幕，
# 含被推到最外的那几手）；1920×1080 与 1280×720 下牌连标签都在安全区内、不压讲解条、跳过教学、已出列、状态条；
# 反证：牌强行摆回台中时同一量法量得出压人；换窗口尺寸重新排版后仍在两侧；
# 收牌后与下一手摊牌时复原；非 hold 手（正式单挑）亮牌位置不变。
extends UiWalkTest

## 主用例走完整套引导（到正式单挑开局），反证走到第 5 课（第 4 次交锋）为止；按游戏时间计上限（GameTimeBudget）。
const ALL_LESSONS: int = 99
const PROOF_LESSON: int = 5
## 整套引导（11 课）按真实时间放约 2 分钟，留一倍余量；引导一结束（duel_tutorial active=false）就收。
const BUDGET_SECONDS: float = 240.0

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	await super()


func after_each() -> void:
	get_tree().root.size = _window
	await super()


func test_hold_cards_stay_clear_of_fighters() -> void:
	if not ready_to_walk():
		return
	var seen: Dictionary = await _walk(false, ALL_LESSONS)
	var done: bool = seen["ended"]
	assert_true(done, "走完了整套引导")
	var low: float = seen["min_x"]
	var high: float = seen["max_x"]
	gut.p("两人画面最左 %.0f、最右 %.0f（屏幕像素）" % [low, high])
	var checked: Dictionary = seen["checked"]
	var acted: Dictionary = seen["acted"]
	var boxed: int = seen["boxed"]
	var hits: Array[String] = seen["hits"]
	assert_gt(checked.size(), 1, "走过几手讲解停留的亮牌：%s" % [checked.keys()])
	assert_gt(acted.size(), 0, "牌在两侧时人物在出招、受击或垫步：%s" % [acted.keys()])
	assert_gt(boxed, 0, "量到了两人的屏幕范围")
	assert_eq(hits, [] as Array[String], "两张牌不压人物")


## 反证（主导 12-09）：同样几手，每帧把两张牌强行摆回台中（改前的位置），这套量法必须量出压人。
func test_cards_forced_back_to_center_are_caught() -> void:
	if not ready_to_walk():
		return
	var seen: Dictionary = await _walk(true, PROOF_LESSON)
	var hits: Array[String] = seen["hits"]
	var boxed: int = seen["boxed"]
	assert_gt(boxed, 0, "量到了两人的屏幕范围")
	assert_gt(hits.size(), 0, "牌摆回台中时量得出压到人物")


## 走新手引导到第 last 课：hold 手的牌挪到两侧且补间放完后，逐帧把两人当前这一帧的画面范围投到屏幕，
## 与两张牌的矩形比。center 为真时每帧先把两张牌摆回台中再量（反证）。
func _walk(center: bool, last: int) -> Dictionary:
	main.combat_host.speed = 2.0
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = -1
	var service: CombatService = ctx.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	service.deck_tutorial = true
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = data.id_of(&"original:person:1")
	var ended: Array[bool] = [false]
	var watch: Callable = func(event: GameEvent) -> void:
		if event.type == &"combat.duel_tutorial" and not event.data.get("active", false):
			ended[0] = true
	ctx.events.emitted.connect(watch)
	var runner: Callable = func() -> void: await service.run_duel(ctx, setup)
	runner.call()
	var seen: Dictionary = {
		"checked": {},
		"acted": {},
		"boxed": 0,
		"hits": [] as Array[String],
		"min_x": INF,
		"max_x": -INF
	}
	var hits: Array[String] = seen["hits"]
	var budget: GameTimeBudget = GameTimeBudget.new(BUDGET_SECONDS)
	var lesson: int = 0
	while budget.left() and lesson <= last and not ended[0]:
		await get_tree().process_frame
		budget.spend(self)
		var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
		if view == null or view.deck == null:
			continue
		var board: HdDuelDeckBoard = view.deck
		if board.deal_waiting and board.pool.waiting and not board.pool.busy:
			# 第 11 课重新洗牌发牌：照玩家点牌堆。
			board.start_shuffle()
			continue
		var aside: bool = board.aside.on
		if aside and (center or _slots_settled(board)):
			if center:
				_force_center(board)
			var spec: DeckDuelSpec = board.get(&"_spec")
			var tag: String = "第 %d 课" % spec.tutorial.get("lesson", 0)
			var checked: Dictionary = seen["checked"]
			checked[tag] = true
			var bodies: Array[Rect2] = []
			for side: int in 2:
				var sprite: Hd2dIndexedSprite = view.sprites[side]
				if sprite == null:
					continue
				if sprite.state != &"idle":
					var acted: Dictionary = seen["acted"]
					acted[tag] = true
				var box: Rect2 = _screen_box(view, sprite)
				bodies.append(box)
				var low: float = seen["min_x"]
				var high: float = seen["max_x"]
				seen["min_x"] = minf(low, box.position.x)
				seen["max_x"] = maxf(high, box.end.x)
			if bodies.size() == 2:
				seen["boxed"] += 1
			for body: Rect2 in bodies:
				for card: HdDuelDeckCard in board.get(&"_slots"):
					if card.visible and card.get_global_rect().intersects(body):
						hits.append("%s %s" % [tag, body])
		if board.waiting and not board.paused:
			lesson = await _lesson_step(board, last)
	ctx.events.emitted.disconnect(watch)
	seen["ended"] = ended[0]
	return seen


## 反证用：两张牌摆回台中（改前的位置与大小）。
func _force_center(board: HdDuelDeckBoard) -> void:
	var k: float = board.call(&"_k")
	var slots: Array[HdDuelDeckCard] = board.get(&"_slots")
	for index: int in 2:
		slots[index].position = board.call(&"_at_v", HdDuelDeckAside.CENTER[index])
		slots[index].size = HdDuelDeckAside.SIZE * k


func test_relayout_keeps_cards_aside_and_reset_restores() -> void:
	var board: HdDuelDeckBoard = await _board()
	var spec: DeckDuelSpec = board.get(&"_spec")
	spec.tutorial["hold"] = true
	board.show_exchange({"player_name": "重劈", "enemy_name": "架", "push_enemy": 17})
	await get_tree().create_timer(1.5).timeout
	_assert_slots(board, true, "讲解停留：牌在两侧")
	get_tree().root.size = Vector2i(1280, 720)
	await _frames(4)
	_assert_slots(board, true, "换窗口尺寸重新排版后仍在两侧")
	get_tree().root.size = Vector2i(1920, 1080)
	await _frames(4)
	_assert_slots(board, true, "换回来也在两侧")
	board.call(&"_reset_slots")
	var reset: bool = board.aside.on
	assert_false(reset, "收牌后复原到台中")


## RC-096（RC32 实机复现）：hold 手亮牌挪到两侧后进入讲解停留（EXPLAIN），show_spec 不得把 aside.on 清零、
## _place_pair 不得把两张牌拉回屏幕中央挡人；到下一手选牌才复原。
func test_explain_step_keeps_hold_cards_aside() -> void:
	var board: HdDuelDeckBoard = await _board()
	var spec: DeckDuelSpec = board.get(&"_spec")
	spec.tutorial = {"step": DeckDuelTutorial.ASK, "lesson": 2, "hold": true}
	board.show_exchange({"player_name": "劈", "enemy_name": "上前", "push_enemy": 10})
	await get_tree().create_timer(1.2).timeout
	_assert_slots(board, true, "演出期间牌在两侧")
	var explain: DeckDuelSpec = spec
	explain.tutorial = {
		"step": DeckDuelTutorial.EXPLAIN, "lesson": 2, "text": "劈中了，把他推后一截。", "hold": true
	}
	board.show_spec(explain)
	await _frames(4)
	assert_true(board.aside.on, "进入讲解停留时保持 aside.on")
	_assert_slots(board, true, "讲解停留期间两张牌仍留在屏幕左右两侧、不回中央")
	var versus_node: Variant = board.tutorial.get(&"_versus")
	var versus: Label = versus_node if versus_node is Label else null
	assert_not_null(versus)
	if versus != null:
		assert_false(versus.visible, "牌分居两侧时隐藏中央“对”字")
	var next_spec: DeckDuelSpec = spec
	next_spec.tutorial = {"step": DeckDuelTutorial.ASK, "lesson": 3}
	board.show_spec(next_spec)
	await _frames(4)
	assert_false(board.aside.on, "进入下一手选牌后复原 aside.on")


## 主导 12-09：引导下一课自己摆牌、不走收牌时，挪开的状态也要在下一手摊牌时复原。
func test_next_hand_restores_center() -> void:
	var board: HdDuelDeckBoard = await _board()
	var spec: DeckDuelSpec = board.get(&"_spec")
	spec.tutorial["hold"] = true
	board.show_exchange({"player_name": "劈", "enemy_name": "上前", "push_enemy": 10})
	await get_tree().create_timer(1.0).timeout
	var moved: bool = board.aside.on
	assert_true(moved, "讲解停留：挪到两侧")
	board.show_spec(spec)
	var after: bool = board.aside.on
	assert_false(after, "下一手摊牌时复原")


## 主导 12-09：贴边位置在 1920×1080 与 1280×720 下（连牌顶标签）都在安全区内，不压牌桌部件；两牌齐平（用户 12-09）。
func test_sides_inside_safe_area_and_clear_of_parts() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		get_tree().root.size = size
		var board: HdDuelDeckBoard = await _board()
		var spec: DeckDuelSpec = board.get(&"_spec")
		spec.tutorial["hold"] = true
		board.show_exchange({"player_name": "重劈", "enemy_name": "架", "push_enemy": 17})
		await get_tree().create_timer(1.0).timeout
		var safe: Rect2 = DisplayLayout.safe_rect(board.get_viewport_rect().size)
		var parts: Array[Control] = []
		for name: StringName in HdDuelDeckAside.BOARD_PARTS:
			var node: Object = board.get(name)
			parts.append(node as Control)
		for name: StringName in HdDuelDeckAside.TUTORIAL_PARTS:
			var node: Object = board.tutorial.get(name)
			parts.append(node as Control)
		var pair: Array[HdDuelDeckCard] = board.get(&"_slots")
		assert_almost_eq(pair[0].position.y, pair[1].position.y, 0.5, "%s：两牌顶边同高" % size)
		for card: HdDuelDeckCard in pair:
			var rect: Rect2 = card.get_global_rect()
			rect = rect.grow_side(SIDE_TOP, rect.size.y * HdDuelDeckAside.TAG)
			assert_true(safe.encloses(rect), "%s：牌连标签在安全区内 %s" % [size, rect])
			for part: Control in parts:
				if part != null and part.is_visible_in_tree():
					assert_false(
						rect.intersects(part.get_global_rect()),
						"%s：不压 %s %s（牌连标签 %s）" % [size, part.name, part.get_global_rect(), rect]
					)
		board.queue_free()
		await get_tree().process_frame
	get_tree().root.size = Vector2i(1920, 1080)


func test_formal_hand_reveals_in_center() -> void:
	var board: HdDuelDeckBoard = await _board()
	board.show_exchange({"player_name": "刺", "enemy_name": "劈", "push_player": 12})
	await get_tree().create_timer(HdDuelDeckBoard.FLIP_SECONDS + 0.1).timeout
	var aside: bool = board.aside.on
	assert_false(aside, "正式单挑不挪")
	_assert_slots(board, false, "正式单挑亮牌仍在台中")


func _assert_slots(board: HdDuelDeckBoard, aside: bool, why: String) -> void:
	var k: float = board.call(&"_k")
	var slots: Array[HdDuelDeckCard] = board.get(&"_slots")
	for index: int in 2:
		var on: bool = board.aside.on
		assert_eq(on, aside, "%s：挪开状态" % why)
		var want: Vector2 = board.aside.position(board, index)
		assert_almost_eq(slots[index].position.x, want.x, 1.0, "%s（%d）x" % [why, index])
		assert_almost_eq(slots[index].position.y, want.y, 1.0, "%s（%d）y" % [why, index])
		var center: Vector2 = board.call(&"_at_v", HdDuelDeckAside.CENTER[index])
		if aside:
			assert_gt(slots[index].position.distance_to(center), 50.0, "%s（%d）离开台中" % [why, index])
		else:
			assert_almost_eq(slots[index].position.x, center.x, 1.0, "%s（%d）在台中" % [why, index])
		var size: Vector2 = board.aside.size() * k
		assert_almost_eq(slots[index].size.x, size.x, 1.0, "%s（%d）宽" % [why, index])


## 挪开的补间放完（位置到了两侧）才判重叠。
func _slots_settled(board: HdDuelDeckBoard) -> bool:
	var slots: Array[HdDuelDeckCard] = board.get(&"_slots")
	for index: int in 2:
		if not slots[index].visible:
			return false
		var want: Vector2 = board.aside.position(board, index)
		if slots[index].position.distance_to(want) > 1.0:
			return false
	return true


## 人物这一帧实际画出的范围（drawn_bounds：含后撤，米）投到屏幕上的矩形；投影同视图的 _fighter_rects
## （舞台相机、子视口到牌桌的缩放与原点），但取当前这一帧而不是整段动作的并集（并集含整个步幅与剑弧，过宽）。
func _screen_box(view: Hd2dDuelView, sprite: Hd2dIndexedSprite) -> Rect2:
	var board: Hd2dOverlayViewport = view.board
	var camera: Camera3D = board.stage.camera()
	var viewport: SubViewport = board.viewport
	var scale: Vector2 = board.size / Vector2(viewport.size)
	var origin: Vector2 = board.get_global_rect().position
	var local: Rect2 = sprite.drawn_bounds()
	var low: Vector3 = sprite.to_global(Vector3(local.position.x, local.position.y, 0))
	var high: Vector3 = sprite.to_global(Vector3(local.end.x, local.end.y, 0))
	var a: Vector2 = camera.unproject_position(low) * scale + origin
	var b: Vector2 = camera.unproject_position(high) * scale + origin
	return Rect2(a.min(b), (a - b).abs())


## 照新手引导分镜作答一步，返回这一步的课次。
func _lesson_step(board: HdDuelDeckBoard, last: int) -> int:
	var spec: DeckDuelSpec = board.get(&"_spec")
	var info: Dictionary = spec.tutorial
	if info.is_empty():
		return last + 1
	var lesson: int = info["lesson"]
	if lesson > last:
		return lesson
	var tutorial: HdDuelDeckTutorial = board.tutorial
	match info["step"]:
		DeckDuelTutorial.ASK:
			var allow: Array = info.get("allow", [])
			var pick: int = 0 if allow.is_empty() else spec.actions.find(StringName(str(allow[0])))
			if allow.is_empty():
				# 自由出牌的课（第 11 课）照代打策略出。
				pick = DeckDuelPolicy._choose(spec)
			board.call(&"_answer", DeckDuelSpec.PLAY, maxi(pick, 0))
		DeckDuelTutorial.END:
			tutorial.ended.emit(0)
		DeckDuelTutorial.RESULT:
			board.call(&"_answer", DeckDuelSpec.PLAY, 0)
		_:
			if tutorial.waits_for_table():
				board.hand.table_toggled.emit()
			else:
				tutorial.continued.emit()
	await _frames(2)
	return lesson


func _board() -> HdDuelDeckBoard:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.show_spec(DeckDuelFlow.turn_spec(table, &"attack"))
	await get_tree().process_frame
	return board


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame
