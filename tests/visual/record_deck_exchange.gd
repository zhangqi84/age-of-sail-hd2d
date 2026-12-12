# 验收：无（RC-096 甲板读招交锋演出的录像夹具，画面交主导与用户核）
# RC-096 录像：正式装配（GameMain 照生产启动、新开一局、HD 界面层），正式甲板读招，
# 在指定港口陆上（默认伦敦 29）由指定主角（默认奥托 2）对指定对手（默认马修 75）打一场，代打按
# test_duel_deck_formal_flow 的出法（第一张够得着的牌，够不着就上前），打满 --rounds 次交锋（默认 5）后退出。
# 种子固定，每次录的出牌与对手出招一致（改动前后可逐手对比）。
# 用法：godot --path . --write-movie <文件.avi> --fixed-fps 30
#   -s res://tests/visual/record_deck_exchange.gd -- --data <数据目录>
#   [--hero 2] [--opponent 75] [--port 29] [--rounds 5] [--seed 7]
#   [--size 1920x1080] [--peek] [--frames <目录>] [--limit N] [--rival <对手原型键，如 rival_3、old_sailor>]
extends SceneTree

var _data: String = "res://data"
var _hero: int = 2
var _opponent: int = 75
var _port: int = 29
var _rounds: int = 5
var _seed: int = 7
var _size: Vector2i = Vector2i(1920, 1080)
var _peek: bool = false
## 每帧自己抓视口图存成 JPG（--frames <目录>）：Godot 写影片取工程视口尺寸 1280×720，抓视口图才是窗口实际的 1920×1080。
var _frames: String = ""
## 只录这么多帧就退出（验证录法用，0 为不限）。
var _limit: int = 0
## 对手改用指定原型的素材（hd2d:duel:<键>），录各原型的垫步、重受击用；空则按人物取。
var _rival: String = ""
var _rows: Array[Dictionary] = []


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--data":
				_data = value
			"--hero":
				_hero = int(value)
			"--opponent":
				_opponent = int(value)
			"--port":
				_port = int(value)
			"--rounds":
				_rounds = int(value)
			"--seed":
				_seed = int(value)
			"--size":
				var parts: PackedStringArray = value.split("x")
				_size = Vector2i(int(parts[0]), int(parts[1]))
			"--peek":
				_peek = true
			"--frames":
				_frames = value
			"--limit":
				_limit = int(value)
			"--rival":
				_rival = value
	_run.call_deferred()


func _run() -> void:
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.from_environment()
	var data: GameData = GameData.load_from(_data)
	main.content_directory = _data
	main.injected_data = data
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(_message: String) -> void: pass
	)
	root.add_child(main)
	await main.flow_finished
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	if _peek:
		var screen: int = DisplayServer.get_primary_screen()
		var corner: Vector2i = (
			DisplayServer.screen_get_position(screen) + DisplayServer.screen_get_size(screen)
		)
		DisplayServer.window_set_position(corner - Vector2i(40, 40))
	root.size = _size
	Hd2dStage.preferred_tier = Hd2dStage.TIER_HIGH
	var events: EventBus = EventBus.new()
	events.emitted.connect(main._event)
	var session: GameSession = GameSession.new(data, main.interaction, events)
	session.content_directory = _data
	session.duel_rules = CombatService.DUEL_DECK
	session.adopt(GameState.new_game(data, 0))
	var hero_id: int = data.id_of(StringName("original:person:%d" % _hero))
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	session.deck_tutorial = false
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, EventBus.new())
	main.session = session
	main.presentation.attach_session(session)
	main.combat_host.configure(session, main.interaction, main.ui, ArtResolver.new(_data))
	main.combat_host.speed = 1.0
	if main.presentation.title_screen != null:
		main.presentation.title_screen.visible = false
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = _port
	ctx.rng.main = GameRng.create_main(_seed)
	ctx.combat_presentation = Callable(main, &"_present_combat_sfx")
	var service: CombatService = ctx.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	var opponent_id: int = data.id_of(StringName("original:person:%d" % _opponent))
	for id: int in [hero_id, opponent_id]:
		ctx.state.person(id).swordplay = 85
	for frame: int in 30:
		await process_frame
	ctx.events.emitted.connect(_on_event)
	if not _frames.is_empty():
		DirAccess.make_dir_recursive_absolute(_frames)
		_grab()
	_watch(main)
	_drive(main)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = opponent_id
	await service.run_duel(ctx, setup)
	print("NK2_RC096 duel ended")
	_print_rows()
	ToolQuit.quit(self, 0)


func _on_event(event: GameEvent) -> void:
	if event.type == &"combat.duel_deck_exchange":
		var data: Dictionary = event.data
		(
			_rows
			. append(
				{
					"note": data.get("note"),
					"kinds": "%s/%s" % [data.get("player_kind"), data.get("enemy_kind")],
					"push": "%s/%s" % [data.get("push_enemy"), data.get("push_player")],
					"names": "%s/%s" % [data.get("player_name"), data.get("enemy_name")],
					"seen": [{}, {}],
				}
			)
		)


## 每画完一帧存一张（写影片时帧步长固定，存下的帧与影片逐帧对应）。
func _grab() -> void:
	var index: int = 0
	while true:
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		image.save_jpg(_frames.path_join("%05d.jpg" % index), 0.92)
		if index == 0:
			print("NK2_RC096_FRAME size=%s" % image.get_size())
		index += 1
		if _limit > 0 and index >= _limit:
			ToolQuit.quit(self, 0)
			return


## 逐帧记下这一手双方播过的动作（不含待机）。
func _watch(main: GameMain) -> void:
	while true:
		await process_frame
		# 退出时 main 先于这两个循环释放：不再访问，结束循环。
		if not is_instance_valid(main):
			return
		var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
		if view == null or _rows.is_empty():
			continue
		var seen: Array = _rows[-1]["seen"]
		for side: int in 2:
			var sprite: Hd2dIndexedSprite = view.sprites[side]
			if sprite != null and sprite.state != &"idle":
				var row: Dictionary = seen[side]
				row[String(sprite.state)] = true


func _print_rows() -> void:
	for index: int in _rows.size():
		var row: Dictionary = _rows[index]
		var seen: Array = row["seen"]
		var mine: Dictionary = seen[0]
		var theirs: Dictionary = seen[1]
		print(
			(
				"NK2_RC096_ROW %d|%s|%s|%s|%s|%s|%s"
				% [
					index + 1,
					row["note"],
					row["names"],
					row["kinds"],
					row["push"],
					str(mine.keys()),
					str(theirs.keys())
				]
			)
		)


func _drive(main: GameMain) -> void:
	var asks: int = 0
	var started: int = 0
	var rival_set: bool = _rival.is_empty()
	while true:
		await process_frame
		# 退出时 main 先于这两个循环释放：不再访问，结束循环。
		if not is_instance_valid(main):
			return
		var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
		if view != null and not rival_set:
			rival_set = true
			view.debug_prefix[1] = "hd2d:duel:" + _rival
			view.call(&"_load_fighter", 1, -1)
		if view == null or view.deck == null:
			continue
		var board: HdDuelDeckBoard = view.deck
		if board.deal_waiting and not board.pool.busy and board.pool.waiting:
			await create_timer(0.8).timeout
			board.start_shuffle()
			continue
		if not board.waiting or board.paused:
			continue
		var spec: DeckDuelSpec = board.get(&"_spec")
		if spec.finished != 2:
			await create_timer(2.0).timeout
			board.call(&"_answer", DeckDuelSpec.PLAY, 0)
			continue
		if started == 0:
			started = Time.get_ticks_msec()
		if spec.exchange >= _rounds:
			print(
				(
					"NK2_RC096 rounds=%d seconds=%.1f"
					% [spec.exchange, (Time.get_ticks_msec() - started) / 1000.0]
				)
			)
			await create_timer(1.0).timeout
			_print_rows()
			ToolQuit.quit(self, 0)
			return
		asks += 1
		# 像玩家一样停一下再出（每手都一样，改前改后一致）。
		await create_timer(0.6).timeout
		# 走界面自己的出牌（选中的牌扣着滑到桌中），和玩家点“出牌”一样。
		var action: int = _pick(board, spec)
		var hand: HdDuelDeckHand = board.hand
		var index: int = -1
		for item: int in hand.items.size():
			var item_action: int = hand.items[item].get(&"action")
			if item_action == action:
				index = item
				break
		if index >= 0:
			hand.select(index)
			await create_timer(0.3).timeout
			hand.call(&"_commit", index)
		else:
			board.call(&"_answer", DeckDuelSpec.PLAY, action)


static func _pick(board: HdDuelDeckBoard, spec: DeckDuelSpec) -> int:
	for card: HdDuelDeckCard in board.hand.cards:
		if not card.locked and not card.far and card.action >= 0:
			return card.action
	var forward: int = spec.actions.find(DeckDuelSide.FORWARD)
	return forward if forward >= 0 else 0
