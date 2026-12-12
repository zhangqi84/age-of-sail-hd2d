# 验收：无（docs/design/duel-deck.md §9 甲板读招原型的开窗试玩与实拍夹具；非 GUT，带窗口运行）。
# 和游戏里一样起 GameMain、按 HD-2D 视图开甲板单挑（真实数据：若昂对卡特琳娜），规则切到甲板读招，玩家自己用鼠标或键盘打一局。
# --auto：由夹具按“够得着就出推动最大的牌，否则进步”代打，按分镜 ★ 帧截整屏图：进入单挑、开局亮牌、发牌、
# 等待出招、悬停、选中、扣牌、亮牌、结算、背靠船舷（第一次进船舷区）、奥义可用（悬停奥义钮）、牌表、终局；
# 亮牌区第一次出现奥义或名器的紫色标签时另截一张 effect。
# 切图从美术交付目录读时加 --duel-art=<绝对目录>（见 HdDuelDeckArt）。
# 用法：godot --path . -s res://tests/visual/play_deck_duel.gd --
#   [--outpath <目录>] [--data <数据目录>] [--auto] [--level <主角战斗等级，默认 30>]
#   [--size <宽>x<高>，默认 1920x1080] [--gear <名器道具键，可多次>] [--seed <主随机种子>]
#   [--start-balance <开局余额，玩家视角 0–200>] [--start-momentum <玩家开局气势>]（摆拍奥义可用）
#   [--end win|lose]（摆拍终局：发完牌直接摆出胜或负的结果画面，拍一张就退出）
#   [--beats]（拍完第一次出牌的亮牌、结算两拍就退出）[--rail]（摆拍背靠船舷，拍一张就退出）
#   （--end、--rail、--near 是摆拍，只在代打路径里生效，自动打开 --auto）
#   [--near]（摆拍贴身：拍等出招与悬停各一张就退出）[--reach]（正式档也先上前到贴身再出牌）[--peek]（窗口留一角在主屏右下）[--dry]（空跑：不截图只打时点）
#   [--reach-distance N]（--reach 上前到距离 N）[--mirror-plate]（摆拍结算块镜像到右侧）
#   [--formal]（正式装配：生产启动、新开一局、界面层正常显示，海上甲板单挑）
#   [--dim-probe <不能出不透明度>,<够不着不透明度>]（摆拍两档压暗：发完牌把架设成不能出，拍一张就退出）
#   [--shuffle-beats]（洗牌演出分镜 S3～S7 各定格拍一张，再拍发牌起手一张就退出）
#   [--port <港口号>]（正式档在该港陆上单挑：城市侧视街景，代替甲板）
#   [--percent 125]（界面倍率 80/90/100/125/150，规划 C3 多倍率对照；牌桌按窗口缩放，不跟这个倍率）
#   [--hero <原版人物号>]（玩家换主角）[--prefer <牌>]（走近后出这张；不录像时拍出牌前手牌与亮牌后退出）
extends SceneTree

var _output: String
var _data: String = "res://data"
var _auto: bool = false
var _level: int = 30
var _shots: int = 0
var _size: Vector2i = Vector2i(1920, 1080)
var _gear: Array[StringName] = []
var _seed: int = -1
## 摆拍：开局余额（玩家视角）与玩家气势，拍“奥义可用”“终局·胜”。
var _start_balance: int = -1
var _start_momentum: int = 0
## 录像模式：不截图，开局到第一手出牌放完就退出（配 Godot 的 --write-movie 用）。
var _clip: bool = false
## 录像：走近后优先出这张牌（如 kick），出完这一手再收（配 --clip）。
var _prefer: StringName = &""
var _prefer_done: bool = false
## 动画速度（玩家设置可能是快进档）；小于 0 时不改。录像看动作时用 1。
var _anim_speed: float = -1.0
## 玩家这一侧换成某套单挑动作包（核对各人动作用，如 hd2d:duel:rival_0）。
var _hero_pack: String = ""
var _effect_shot: bool = false
var _rail_shot: bool = false
var _ult_shot: bool = false
var _table_shot: bool = false
## 玩家换成别的主角（原版人物号 n），拍各主角的专属牌、奥义牌面；对手仍是卡特琳娜（玩家是她时换若昂）。
var _hero: int = -1
var _percent: int = 100
## 非正式档自建的上下文：退出时先换掉它的状态，单挑流程的 owns() 判否、自己收尾。
var _ctx: FlowContext
## 摆拍压暗档：发完牌（一步之外，攻牌带“够不着”）把架设成不能出，按“不能出,够不着”两个不透明度拍一张就退出。
var _dim_probe: String = ""
## 摆拍终局：--end win|lose 时发完牌第一次询问就直接摆出终局（结果卷轴、胜负动作），拍一张就退出，
## 不靠代打打赢（代打策略笨，摆近船舷也常输）。
var _end_as: int = 0
## 摆拍背靠船舷（--rail）：发完牌第一次询问把余额摆到船舷区，拍一张就退出。
var _rail: bool = false
## 摆拍“贴身”（--near）：发完牌第一次询问把距离摆成 1（状态签“贴身”；定稿 B/05 写“一步之内”），拍等出招与悬停各一张就退出。
var _near: bool = false
## 摆拍“够得着”（--reach）：正式档也按规则先上前（最多两手）到贴身（距离 1）再出牌，亮牌、结算两拍托盘里的牌不显示“够不着”
## （只改界面距离会让规则按真实距离判够不着、打成平手，11-20 亮牌两拍因此超时）
## （定稿 B/09、B/10 是够得着的局面，主导 11-20：别让摆拍造成与定稿的假差异）。
var _reach: bool = false
## --reach 上前到哪一档距离（--reach-distance，默认 1 贴身；2 是一步之外，结算块应照定稿居中）。
var _reach_to: int = 1
## 摆拍结算块镜像到右侧（--mirror-plate）：把主角的身体范围当作贴在画面左边，结算块左侧放不下，
## 应挪到对手右侧并让开右上已出、牌背那一排（方案 D，主导 11-21 要求夹具有这一例）。
var _mirror_plate: bool = false
## 空跑（--dry）：不截图、不等画完，只打时点日志；无头模式下 frame_post_draw 不来，截图会卡死（主导 11-21：
## 拍前先在服务器空跑，确认各时点都能触发）。
var _dry: bool = false
## 洗牌演出分镜：在牌摞的关键帧上把补间定住拍图（S3 收牌、S4 分两半、S5 交错落牌、S6 拱起、S7 切牌）。
var _shuffle_beats: bool = false
var _beat_shots: int = 0
## 窗口留一角在主屏右下（--peek）：整窗放屏外时 macOS 会把进程停住（11-20 两次整进程不再出帧），
## 留 40 像素在屏内不抢焦点、也不挡别人。
var _peek: bool = false
## 只拍亮牌、结算两拍：拍完结算那一拍就退出（--beats）。
var _beats_only: bool = false
## 正式装配（--formal）：GameMain 照生产启动（标题流程走完），再像新游戏一样开一局、接上会话与界面，
## 界面层整层正常显示，单挑经正式会话的战斗服务打（接舷甲板）。给用户看的图用这一档。
var _formal: bool = false
## 正式档的陆上单挑港口号；-1 为海上甲板。
var _port: int = -1


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("deck-duel")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size():
		match args[index]:
			"--outpath":
				_output = args[index + 1]
			"--data":
				_data = args[index + 1]
			"--auto":
				_auto = true
			"--level":
				_level = int(args[index + 1])
			"--size":
				var parts: PackedStringArray = args[index + 1].split("x")
				_size = Vector2i(int(parts[0]), int(parts[1]))
			"--gear":
				_gear.append(StringName(args[index + 1]))
			"--start-balance":
				_start_balance = int(args[index + 1])
			"--reach-distance":
				_reach_to = int(args[index + 1])
			"--mirror-plate":
				_mirror_plate = true
			"--clip":
				_clip = true
			"--shuffle-beats":
				_shuffle_beats = true
			"--prefer":
				_prefer = StringName(args[index + 1])
			"--anim-speed":
				_anim_speed = float(args[index + 1])
			"--formal":
				_formal = true
			"--port":
				_port = int(args[index + 1])
			"--beats":
				_beats_only = true
			"--peek":
				_peek = true
			"--dry":
				_dry = true
			"--near":
				_near = true
				_auto = true
			"--reach":
				_reach = true
			"--rail":
				_rail = true
				_auto = true
			"--end":
				_end_as = 1 if args[index + 1] == "win" else -1
				_auto = true
			"--hero-pack":
				_hero_pack = args[index + 1]
			"--start-momentum":
				_start_momentum = int(args[index + 1])
			"--seed":
				_seed = int(args[index + 1])
			"--dim-probe":
				_dim_probe = args[index + 1]
			"--hero":
				_hero = int(args[index + 1])
			"--percent":
				_percent = int(args[index + 1])
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	if _formal:
		await _run_formal()
		return
	var main: GameMain = _new_main()
	main.views = ViewSet.new()
	# 注入数据：跳过片头视频，标题画面的阶段切换在开打前就发完（否则会清掉单挑视图）。
	var data: GameData = GameData.load_from(_data)
	main.injected_data = data
	root.add_child(main)
	for frame: int in 120:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	_peek_corner()
	root.size = _size
	if _percent != 100:
		UiScale.configure(UiScale.detected_device(), _percent, Vector2(_size))
		UiScale.announce()
	Hd2dStage.preferred_tier = Hd2dStage.TIER_HIGH
	# 真实数据开局：主角若昂，对手卡特琳娜（人名、头像、单挑素材都是正式的）。
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, main.interaction, events, Services.for_state(state, data, events)
	)
	if _seed >= 0:
		ctx.rng.main = GameRng.create_main(_seed)
	# 和游戏里一样：每次交锋的演出由视图放完再往下走。
	ctx.combat_presentation = Callable(main, &"_present_combat_sfx")
	var service: CombatService = ctx.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	service.deck_extra_gear = _gear
	if _hero >= 0:
		state.player.hero_id = data.id_of(StringName("original:person:%d" % _hero))
	var hero: Person = state.person(state.player.hero_id)
	hero.swordplay = 85
	hero.battle_level = _level
	var opponent_id: int = data.id_of(StringName("original:person:%d" % (0 if _hero == 1 else 1)))
	var enemy: Person = state.person(opponent_id)
	enemy.swordplay = 85
	enemy.battle_level = 22
	var owner: GameSession = GameSession.new(data, main.interaction, events)
	owner.ctx = ctx
	_ctx = ctx
	var art: ArtResolver = ArtResolver.new(_data, "res://content/art")
	main.combat_host.configure(owner, main.interaction, main.ui, art)
	events.emitted.connect(main.combat_host.on_event)
	main.ui.visible = false
	# 界面层整层藏起，只把右上角设置齿轮挪到最上层的画布上（RC-342 要看对手名牌让开齿轮）。
	var top: CanvasLayer = CanvasLayer.new()
	top.layer = 100
	main.add_child(top)
	main.presentation.preference_button.reparent(top)
	if main.presentation.title_screen != null:
		main.presentation.title_screen.visible = false
	if _auto:
		_drive(main)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = opponent_id
	setup.debug_balance = _start_balance
	setup.debug_momentum = _start_momentum
	var outcome: DuelOutcome = await service.run_duel(ctx, setup)
	print("NK2_DECK_DUEL balance=%d exchanges=%d" % [outcome.balance, outcome.exchanges])
	if _auto:
		_quit(0)


## 代打：开局连拍亮牌、洗牌、发牌中、发完四张；第二手前截亮牌；第一次出现奥义或名器标签截效果；
## 终局结果画面截一张再点继续。
func _drive(main: GameMain) -> void:
	var asked: int = 0
	var walked: int = 0
	var framed: bool = false
	var view: Hd2dDuelView
	# 人物精灵建时就取走速度，要在单挑视图建好之前改（玩家设置可能是快进档）。
	if _anim_speed >= 0.0:
		main.combat_host.speed = _anim_speed
	while view == null:
		await process_frame
		view = main.combat_host.duel as Hd2dDuelView
	if not _hero_pack.is_empty():
		view.debug_prefix[0] = _hero_pack
		view.call(&"_load_fighter", 0, -1)
	while view.deck == null:
		await process_frame
	if _mirror_plate:
		view.deck.plate.avoid = _left_pinned.bind(view)
	await create_timer(0.5).timeout
	_shot_now("intro")
	# 开局（分镜 2.1）：摊牌停稳后拍，再洗牌；扣牌波浪、洗牌、发牌中各拍一张。
	await _wait_laid(view)
	await _shot("deal_1_faces")
	if _clip:
		await create_timer(1.2).timeout
	if _shuffle_beats:
		await _shoot_shuffle_beats(view)
	view.deck.start_shuffle()
	await create_timer(0.25).timeout
	_shot_now("deal_2_flip")
	await create_timer(0.95).timeout
	_shot_now("deal_3_shuffle")
	await create_timer(1.0).timeout
	_shot_now("deal_4_dealing")
	while true:
		await process_frame
		view = main.combat_host.duel as Hd2dDuelView
		if view == null or view.deck == null or not view.deck.waiting:
			continue
		var spec: DeckDuelSpec = view.deck.get(&"_spec")
		if (_end_as != 0 or _rail or _near) and spec.finished == 2:
			await _stage_end(view, spec)
			return
		if spec.finished != 2:
			# 等胜负动作（倒地、胜利）放完、托盘收到底再拍。
			await _until_end(view, spec.finished)
			await _shot("end")
			view.deck.call(&"_answer", DeckDuelSpec.PLAY, 0)
			return
		asked += 1
		if asked == 1:
			await _shot("deal_5_sorted")
			if not _dim_probe.is_empty():
				await _probe_dim(view.deck.hand)
				_quit(0)
				return
		if _clip and _prefer != &"" and _prefer_done:
			await create_timer(1.0).timeout
			_quit(0)
			return
		if _clip and _prefer == &"" and asked > 1:
			# 录像：第一手（上前）放完就收。
			await create_timer(1.0).timeout
			_quit(0)
			return
		# 先上前到一步之外或贴身（最多两手），攻牌不再全是“够不着”。
		if _prefer != &"" and spec.distance <= 1 and _prefer in spec.actions:
			_prefer_done = true
			if not _clip:
				# 实拍：出这张之前拍手牌（专属牌在最右），出完拍亮牌（专属、奥义牌面）就收。
				await _shot("prefer_hand")
			print("NK2_PREFER_AT frame=%d" % Engine.get_process_frames())
			view.deck.call(&"_answer", DeckDuelSpec.PLAY, spec.actions.find(_prefer))
			if not _clip:
				await create_timer(0.75).timeout
				_shot_now("prefer_reveal")
				_quit(0)
				return
			continue
		if _prefer != &"" and spec.distance > 1:
			view.deck.call(&"_answer", DeckDuelSpec.PLAY, spec.actions.find(DeckDuelSide.FORWARD))
			continue
		# 正式装配开局的若昂没有装备，远处连上两步常被一路推到船舷；正式档不先上前，直接出够得着的牌。
		if spec.distance > _reach_to and walked < 2 and (not _formal or _reach):
			walked += 1
			view.deck.call(&"_answer", DeckDuelSpec.PLAY, spec.actions.find(DeckDuelSide.FORWARD))
			continue
		if not framed:
			framed = true
			if asked > 1:
				await _shot("waiting")
			# 正式档常在出牌这一手（第 3 次交锋）就分出胜负，牌表在这里先拍（定稿 B/16 是第 3 次交锋）。
			# 顶栏显示 spec.exchange + 1（询问时这一手还没算进去）；只要已出过牌（有“已出”可记）就拍，
			# 上前一手就到贴身时这一手是第 2 次交锋，也不漏拍。
			if not _table_shot and spec.exchange >= 1:
				_table_shot = true
				view.deck.hand.table_toggled.emit()
				await _shot("table")
				view.deck.hand.table_toggled.emit()
				await _shot("waiting_back")
			# 悬停、选中、扣牌滑入（B 方案 06b、07b、08b）：走界面自己的状态机出牌。
			var hand: HdDuelDeckHand = view.deck.hand
			hand.focus_first()
			# 说明卡只跟玩家挪的焦点（必修第一批）：下面按悬停摆拍。
			hand.announced = true
			for card: HdDuelDeckCard in hand.cards:
				if not card.far and not card.locked:
					hand.call(&"_point", hand.items.find(card))
					break
			await _shot("hover")
			# 说明卡跟牌走（用户 11-10）：最左、中间、最右各悬停一张，再悬停奥义圆钮（有的话）。
			var first: int = hand.hover
			var picks: Array[int] = [
				0, floori((hand.cards.size() - 1) * 0.5), hand.cards.size() - 1
			]
			var names: Array[String] = ["hover_left", "hover_middle", "hover_right"]
			for pick: int in picks.size():
				hand.call(&"_point", hand.items.find(hand.cards[picks[pick]]))
				await _shot(names[pick])
			var last: Control = hand.items[hand.items.size() - 1]
			if last is HdDuelDeckRound:
				hand.call(&"_point", hand.items.size() - 1)
				await _shot("hover_disc")
			hand.call(&"_point", first)
			await _shot("hover_back")
			hand.select(hand.hover)
			await _shot("selected")
			hand.call(&"_commit", hand.selected)
			await create_timer(0.15).timeout
			_shot_now("slide")
			# 亮牌一拍：等两张牌翻开、分出金光与压暗再拍；结算一拍：等中央结论出来、人物动作起手再拍。
			var board: HdDuelDeckBoard = view.deck
			var slots: Array[HdDuelDeckCard] = []
			var held: Array = board.get(&"_slots")
			slots.assign(held)
			# 平手时两张都不金光（outcome 为 0），以托盘换成亮牌摆法为准。
			await _until(func() -> bool: return board.frame.stage == HdDuelDeckFrame.REVEAL)
			await _until(func() -> bool: return slots[0].scale.x > 0.99)
			await _shot_drawn("reveal")
			await _until(func() -> bool: return board.plate.visible)
			await create_timer(0.3).timeout
			await _shot_drawn("settle")
			print(
				(
					"NK2_DECK_PLATE side=%d rect=%s distance=%d"
					% [board.plate.side, board.plate.get_rect(), spec.distance]
				)
			)
			if _beats_only:
				_quit(0)
				break
			continue
		await _extra_shots(view, spec)
		var tags: Node = view.deck.plate.tags
		if not _effect_shot and asked > 1 and tags != null and _has_item_tag(tags):
			_effect_shot = true
			await _shot("effect_%d" % asked)
		view.deck.call(&"_answer", DeckDuelSpec.PLAY, DeckDuelPolicy._choose(spec))


## --mirror-plate：视图给的身体范围里把主角那一格平移到画面左边缘。
func _left_pinned(view: Hd2dDuelView) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var got: Array = view.call(&"_fighter_rects")
	rects.assign(got)
	if not rects.is_empty():
		rects[0].position.x = view.deck.get_global_rect().position.x
	return rects


## 背靠船舷、奥义可用、牌表三帧：各拍第一次出现的时候。
func _extra_shots(view: Hd2dDuelView, spec: DeckDuelSpec) -> void:
	var hand: HdDuelDeckHand = view.deck.hand
	if (
		not _rail_shot
		and (spec.balance <= spec.rail_zone or spec.balance >= spec.max_balance - spec.rail_zone)
	):
		_rail_shot = true
		await _shot("rail")
	if not _ult_shot and DeckDuelSide.ULTIMATE in spec.actions:
		_ult_shot = true
		for disc: HdDuelDeckRound in hand.discs:
			if disc.ultimate:
				hand.call(&"_point", hand.items.find(disc))
		await _shot("ultimate")
	if not _table_shot and spec.exchange >= 3:
		_table_shot = true
		hand.table_toggled.emit()
		await _shot("table")
		hand.table_toggled.emit()


## 亮牌区有奥义或名器标签（规则类标签如对峙不算）。
func _has_item_tag(tags: Node) -> bool:
	var catalog: DeckDuelCatalog = DeckDuelCatalog.load_default()
	var marks: Array[String] = [catalog.say("sources", "secret"), catalog.say("sources", "gear")]
	for child: Node in tags.get_children():
		var label: Label = child as Label
		for mark: String in marks:
			if label != null and label.text.begins_with(mark + "·"):
				return true
	return false


func _shot(label: String) -> void:
	for frame: int in 30:
		await process_frame
	await _shot_drawn(label)


## 等这一帧真的画完再截（窗口在屏外时 macOS 会降频，不等画完可能截到旧帧）。
func _shot_drawn(label: String) -> void:
	if not _dry:
		await RenderingServer.frame_post_draw
	_shot_now(label)


## 逐帧等条件成立，最多 limit 秒（超时也接着拍，日志里记一笔）。
func _until(condition: Callable, limit: float = 8.0) -> void:
	var start: int = Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec() - start > limit * 1000.0:
			print("NK2_DECK_WAIT timeout")
			return
		await process_frame


## 终局画面稳定：托盘收到底、输的一方倒地动作放完（finished：1 你赢、-1 你输）。
func _until_end(view: Hd2dDuelView, finished: int) -> void:
	var loser: Hd2dIndexedSprite = view.sprites[1 if finished > 0 else 0]
	await _until(func() -> bool: return view.deck.frame.tray_drop > 0.999)
	if loser != null:
		await _until(func() -> bool: return loser.state == &"down" and not loser.is_playing())
	await create_timer(0.3).timeout


## --shuffle-beats：洗牌演出 S3～S7 各定格一张，再拍发牌起手一张后退出（退出后不再返回 _drive）。
func _shoot_shuffle_beats(view: Hd2dDuelView) -> void:
	view.deck.pool.beat.connect(_on_beat.bind(view.deck.pool))
	view.deck.start_shuffle()
	await _until(func() -> bool: return _beat_shots >= 5, 30.0)
	# 切牌放完 0.14 秒、纸签淡出 0.15 秒后才发第一张：等到第一张飞在半路再拍。
	await create_timer(0.45).timeout
	_shot_now("s8_deal")
	_quit(0)
	await create_timer(3600.0).timeout


## 洗牌关键帧：把牌摞的补间全部定住（速度 0，之后新建的补间也是 0），拍完再放开。
func _on_beat(name: StringName, pool: HdDuelDeckPool) -> void:
	var labels: Dictionary[StringName, String] = {
		&"gathered": "s3_gathered",
		&"split": "s4_split",
		&"falling": "s5_falling",
		&"arched": "s6_arched",
		&"cut": "s7_cut",
	}
	_set_pool_speed(pool, 0.0)
	var label: String = labels.get(name, String(name))
	await _shot(label)
	_set_pool_speed(pool, 1.0)
	_beat_shots += 1


func _set_pool_speed(pool: HdDuelDeckPool, speed: float) -> void:
	pool.set(&"_speed", speed)
	for tween: Tween in pool.get(&"_tweens"):
		if tween.is_valid():
			tween.set_speed_scale(speed)


func _shot_now(label: String) -> void:
	if _clip:
		return
	_shots += 1
	if _dry:
		print("NK2_DECK_SHOT %s dry" % label)
		return
	var image: Image = root.get_texture().get_image()
	var path: String = _output.path_join("%02d_%s.png" % [_shots, label])
	image.save_png(path)
	print("NK2_DECK_SHOT %s size=%s path=%s" % [label, image.get_size(), path])


func _probe_dim(hand: HdDuelDeckHand) -> void:
	var levels: PackedStringArray = _dim_probe.split(",")
	# 封的是架（阿兰奥义“封架”）；这手没摸到架就借第二张牌摆拍。
	var sealed: HdDuelDeckCard = hand.cards[mini(1, hand.cards.size() - 1)]
	for card: HdDuelDeckCard in hand.cards:
		if card.key == &"parry":
			sealed = card
	sealed.far = false
	var note: Label = sealed.get(&"_note")
	note.text = ""
	note.hide()
	sealed.locked = true
	for card: HdDuelDeckCard in hand.cards:
		card.lock_dim = float(levels[0])
		card.far_dim = float(levels[1])
		card.queue_redraw()
	await create_timer(0.3).timeout
	await _shot("dim_%s_%s" % [levels[0], levels[1]])


## 摆拍终局：拿当前询问改成终局（逼到船舷），视图播胜负动作、牌桌出结果卷轴，等动作放完拍一张就退出。
func _stage_end(view: Hd2dDuelView, spec: DeckDuelSpec) -> void:
	if _near:
		# 贴身（距离 1，B/05、B/06 的“一步之内”）：双方走近，手牌按这一距离重画，多数攻牌够得着。
		spec.distance = 1
		await view.call(&"_deck_walk", 1)
		view.deck.show_spec(spec)
		await _shot("near_waiting")
		var hand: HdDuelDeckHand = view.deck.hand
		hand.announced = true
		for card: HdDuelDeckCard in hand.cards:
			if not card.far and not card.locked:
				hand.call(&"_point", hand.items.find(card))
				break
		await _shot("near_hover")
		_quit(0)
		return
	if _rail:
		# 背靠船舷（B/12）：余额摆进你这侧的船舷区，牌桌照这一问重画（红光、原因、后退钮灰显）。
		spec.balance = spec.rail_zone
		view.deck.show_spec(spec)
		await _until(func() -> bool: return view.deck.rail_glow.visible)
		await create_timer(0.8).timeout
		await _shot("rail_staged")
		_quit(0)
		return
	spec.finished = _end_as
	spec.end_reason = &"rail"
	spec.balance = spec.max_balance if _end_as > 0 else 0
	view.call(&"_play_winner", 0 if _end_as > 0 else 1)
	view.deck.show_spec(spec)
	await _until_end(view, _end_as)
	await _shot("end_win" if _end_as > 0 else "end_lose")
	var result: Control = view.deck.get(&"_result")
	print("NK2_DECK_END rect=%s bodies=%s" % [result.get_rect(), view.deck.plate.bodies(true)])
	_quit(0)


## 正式装配：同 UiWalkTest 的底座。标题流程由脚本答“退出”走完（只结束标题那一轮，进程不退），
## 再按新游戏流程开一局（若昂），会话、界面、单挑宿主都按生产 boot 接好，界面层不藏。
func _run_formal() -> void:
	var main: GameMain = _new_main()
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
	_peek_corner()
	root.size = _size
	Hd2dStage.preferred_tier = Hd2dStage.TIER_HIGH
	var events: EventBus = EventBus.new()
	events.emitted.connect(main._event)
	var session: GameSession = GameSession.new(data, main.interaction, events)
	session.content_directory = _data
	session.adopt(GameState.new_game(data, 0))
	var hero_id: int = data.id_of(&"original:person:0")
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	session.deck_tutorial = false
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, EventBus.new())
	main.session = session
	main.presentation.attach_session(session)
	main.combat_host.configure(session, main.interaction, main.ui, ArtResolver.new(_data))
	if main.presentation.title_screen != null:
		main.presentation.title_screen.visible = false
	var ctx: FlowContext = session.ctx
	# 默认在海上（不在港）：单挑舞台搭甲板（定稿 B 都是甲板）；--port 时在该港陆上，舞台为城市侧视街景。
	ctx.state.world.current_port_id = _port
	if _seed >= 0:
		ctx.rng.main = GameRng.create_main(_seed)
	ctx.combat_presentation = Callable(main, &"_present_combat_sfx")
	var service: CombatService = ctx.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	var hero: Person = ctx.state.person(hero_id)
	hero.swordplay = 85
	hero.battle_level = _level
	var opponent_id: int = data.id_of(&"original:person:1")
	var enemy: Person = ctx.state.person(opponent_id)
	enemy.swordplay = 85
	enemy.battle_level = 22
	for frame: int in 30:
		await process_frame
	if _auto:
		_drive(main)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = opponent_id
	setup.debug_balance = _start_balance
	setup.debug_momentum = _start_momentum
	var outcome: DuelOutcome = await service.run_duel(ctx, setup)
	print("NK2_DECK_DUEL formal balance=%d exchanges=%d" % [outcome.balance, outcome.exchanges])
	if _auto:
		_quit(0)


static func _new_main() -> GameMain:
	return (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain


## 等开局摊牌停稳。看门狗：40 秒还没摊好就打出牌桌状态与帧数后退出（偶发卡在开场，便于查原因，
## 不靠外面的超时杀进程）；退出后停在这里不再往下走。
func _wait_laid(view: Hd2dDuelView) -> void:
	var since: int = Time.get_ticks_msec()
	var frames: int = Engine.get_frames_drawn()
	while view.deck == null or not view.deck.pool.waiting:
		await process_frame
		if Time.get_ticks_msec() - since > 40000:
			var deck: HdDuelDeckBoard = view.deck
			var parts: Array[String] = [
				"deck=%s" % (deck != null),
				"frames=%d" % (Engine.get_frames_drawn() - frames),
				"paused=%s/%s" % [paused, view.overlay.paused],
			]
			if deck != null:
				parts.append("dealing=%s waiting=%s" % [deck.dealing, deck.deal_waiting])
				parts.append("busy=%s" % deck.pool.busy)
			print("NK2_DECK_STUCK " + " ".join(parts))
			_quit(3)
			await create_timer(3600.0).timeout


func _peek_corner() -> void:
	if not _peek:
		return
	var screen: int = DisplayServer.get_primary_screen()
	var corner: Vector2i = (
		DisplayServer.screen_get_position(screen) + DisplayServer.screen_get_size(screen)
	)
	DisplayServer.window_set_position(corner - Vector2i(40, 40))


## 拍完即退（主导 12-07）：非正式档的单挑流程挂在夹具自建的上下文上，GameMain 收尾不会结束它；
## GameMain 释放后它在已释放的界面上反复取输入（同步返回取消、不让出帧），ToolQuit 的兜底定时器也等不到，
## 每次拍完都要占满外面的 240 秒超时。先换掉上下文的状态让流程按“读档”收尾，再走 ToolQuit。
func _quit(code: int) -> void:
	if _ctx != null:
		_ctx.state = GameState.new()
	ToolQuit.quit(self, code)
