# 验收：无（新手引导分镜-甲板读招.md 的实拍夹具；非 GUT，带窗口运行）。
# 和游戏里一样起 GameMain、按 HD-2D 视图开甲板单挑（若昂对卡特琳娜），先走新手引导（对手换老水手）。
# --auto：由夹具代打，每一步截整屏图，命名为“课次_步骤”（如 L02_ask、L03_explain）；第 8 课先出一张错牌拍猜错；
# 结束页截完点“开始单挑”，正式单挑发牌后退出。不带 --auto 时玩家自己点。
# 用法：godot --path . -s res://tests/visual/play_deck_tutorial.gd --
#   [--outpath <目录>] [--data <数据目录>] [--auto] [--size <宽>x<高>，默认 1920x1080] [--anim-speed <倍数>]
#   [--until <课次>]（拍到这一课的结束就退出）[--locale zh_hans|zh_hant]（只在内存里切界面语言，不写设置）
#   [--resize-at <课次> --resize <宽>x<高>]（拍到这一课时改窗口尺寸，模拟玩家中途拉窗口）
#   [--port <港口 id>]（主角在港内：剧情单挑借港口街景当舞台）
extends SceneTree

var _output: String
var _data: String = "res://data"
var _auto: bool = false
var _size: Vector2i = Vector2i(1920, 1080)
var _anim_speed: float = -1.0
var _until: int = 99
var _shots: int = 0
var _locale: String = ""
var _port: String = ""
var _resize_at: int = 0
var _resize: Vector2i = Vector2i.ZERO


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("deck-tutorial")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size():
		match args[index]:
			"--outpath":
				_output = args[index + 1]
			"--data":
				_data = args[index + 1]
			"--auto":
				_auto = true
			"--size":
				var parts: PackedStringArray = args[index + 1].split("x")
				_size = Vector2i(int(parts[0]), int(parts[1]))
			"--anim-speed":
				_anim_speed = float(args[index + 1])
			"--until":
				_until = int(args[index + 1])
			"--locale":
				_locale = args[index + 1]
			"--port":
				_port = args[index + 1]
			"--resize-at":
				_resize_at = int(args[index + 1])
			"--resize":
				var size_parts: PackedStringArray = args[index + 1].split("x")
				_resize = Vector2i(int(size_parts[0]), int(size_parts[1]))
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	var data: GameData = GameData.load_from(_data)
	main.injected_data = data
	root.add_child(main)
	for frame: int in 120:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	root.size = _size
	Hd2dStage.preferred_tier = Hd2dStage.TIER_HIGH
	if not _locale.is_empty():
		var text: TextService = main.ui.text_service
		var code: StringName = text.package_for(_locale)
		text.set_locale(code)
		UiSkinHd.set_locale(code)
		DeckDuelCatalog.use_text(text)
		var font: Font = UiSkin.body_font(FontResolver.new().resolve(code))
		main.ui._root.theme.default_font = font
	var state: GameState = GameState.from_dict(data.initial_state())
	if not _port.is_empty():
		state.world.current_port_id = int(_port)
		print("NK2_TUTORIAL_PORT %s -> %d" % [_port, state.world.current_port_id])
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, main.interaction, events, Services.for_state(state, data, events)
	)
	ctx.combat_presentation = Callable(main, &"_present_combat_sfx")
	var service: CombatService = ctx.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	service.deck_tutorial = true
	var opponent_id: int = data.id_of(&"original:person:1")
	var owner: GameSession = GameSession.new(data, main.interaction, events)
	owner.ctx = ctx
	var art: ArtResolver = ArtResolver.new(_data, "res://content/art")
	main.combat_host.configure(owner, main.interaction, main.ui, art)
	events.emitted.connect(main.combat_host.on_event)
	main.ui.visible = false
	if main.presentation.title_screen != null:
		main.presentation.title_screen.visible = false
	if _anim_speed >= 0.0:
		main.combat_host.speed = _anim_speed
	if _auto:
		_drive(main)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = opponent_id
	await service.run_duel(ctx, setup)


## 代打：每次牌桌等回答时按引导这一步截图，再照分镜操作。
func _drive(main: GameMain) -> void:
	var view: Hd2dDuelView
	var seen: Dictionary = {}
	var wrong_done: bool = false
	while true:
		await process_frame
		view = main.combat_host.duel as Hd2dDuelView
		if view != null and view.deck != null and view.deck.deal_waiting and view.deck.pool.waiting:
			# 第 11 课重新洗牌发牌：摊牌停稳后拍一张再洗。
			await _shot("L11_deal")
			view.deck.start_shuffle()
			continue
		if view == null or view.deck == null or not view.deck.waiting:
			continue
		var board: HdDuelDeckBoard = view.deck
		var spec: DeckDuelSpec = board.get(&"_spec")
		var info: Dictionary = spec.tutorial
		if info.is_empty():
			# 引导走完，正式单挑开始了。
			await _shot("duel_start")
			ToolQuit.quit(self, 0)
			return
		var lesson: int = info["lesson"]
		if lesson > _until:
			ToolQuit.quit(self, 0)
			return
		if _resize_at > 0 and lesson >= _resize_at and _resize != Vector2i.ZERO:
			DisplayServer.window_set_size(_resize)
			_resize = Vector2i.ZERO
			for frame: int in 30:
				await process_frame
			print("NK2_TUTORIAL_RESIZE %s root=%s" % [DisplayServer.window_get_size(), root.size])
		var step: StringName = info["step"]
		var label: String = "L%02d_%s" % [lesson, step]
		var count: int = seen.get(label, 0)
		seen[label] = count + 1
		if count > 0:
			label += "_%d" % (count + 1)
		var free: bool = lesson == 11 and step == DeckDuelTutorial.ASK
		if not free or count == 0 or not str(info.get("text", "")).is_empty():
			await _shot(label)
		var tutorial: HdDuelDeckTutorial = board.tutorial
		match step:
			DeckDuelTutorial.ASK:
				var hand: HdDuelDeckHand = board.hand
				var allow: Array = info.get("allow", [])
				var pick: int = (
					0 if allow.is_empty() else spec.actions.find(StringName(str(allow[0])))
				)
				if lesson == 8 and not wrong_done:
					wrong_done = true
					pick = spec.actions.find(&"slash")
				elif lesson == 8:
					pick = spec.actions.find(&"kick")
				elif free:
					pick = DeckDuelPolicy._choose(spec)
				var key: StringName = spec.actions[maxi(pick, 0)]
				var item: Control = null
				for candidate: Control in hand.items:
					var own: Variant = (
						candidate.get(&"key")
						if candidate is HdDuelDeckCard
						else candidate.get_meta(&"spot", "")
					)
					if str(own) == String(key):
						item = candidate
				if item != null and not free:
					hand.select(hand.items.find(item))
					await _shot(label + "_selected")
				if item != null:
					hand.play.emit(item)
				else:
					board.call(&"_answer", DeckDuelSpec.PLAY, maxi(pick, 0))
			DeckDuelTutorial.END:
				tutorial.ended.emit(0)
			DeckDuelTutorial.RESULT:
				board.call(&"_answer", DeckDuelSpec.PLAY, 0)
			_:
				if tutorial.waits_for_table():
					board.hand.table_toggled.emit()
					await _shot(label + "_opened")
				else:
					tutorial.continued.emit()


func _shot(label: String) -> void:
	for frame: int in 30:
		await process_frame
	_shots += 1
	var image: Image = root.get_texture().get_image()
	var path: String = _output.path_join("%03d_%s.png" % [_shots, label])
	image.save_png(path)
	print("NK2_TUTORIAL_SHOT %s size=%s path=%s" % [label, image.get_size(), path])
