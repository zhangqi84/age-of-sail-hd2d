# 验收：无（hd2d-battle.md §4.3 单挑人物的实机截帧夹具；非 GUT，带窗口运行）。经真实组合根进 HD-2D 单挑，
# 玩家一方为有单挑素材的主角，逐帧推进一个动作并截下单挑画面区域，供做动图与美术验收。用法：
# godot --path . -s res://tests/visual/capture_hd2d_duel_sprite.gd -- --outpath <目录>
#   [--person 0] [--state attack_1] [--tier high] [--size 1920x1080]
extends SceneTree

var _output: String
var _person: int = 0
var _state: StringName = &"attack_1"
var _tier: String = "high"
var _size: Vector2i = Vector2i(1920, 1080)


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("hd2d-duel-sprite")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--person":
				_person = value.to_int()
			"--state":
				_state = StringName(value)
			"--tier":
				_tier = value
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	# 不注入应答：标题菜单停着等输入，单挑画面盖在上面截。
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(_tier, Hd2dStage.TIER_HIGH)
	var battle_session: BattleSession = CombatFixture.session([], func(_m: String) -> void: pass)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var owner: GameSession = GameSession.new(
		battle_session.ctx.data,
		ScriptedInteraction.new([], func(_m: String) -> void: pass),
		battle_session.ctx.events
	)
	owner.ctx = battle_session.ctx
	main.combat_host.configure(owner, main.interaction, main.ui, ArtResolver.new())
	main.combat_host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": _person, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
	# 标题菜单停在下面等输入（未注入应答），截帧时藏起界面层，只留单挑画面。
	main.ui.visible = false
	if main.presentation.title_screen != null:
		main.presentation.title_screen.visible = false
	await view.drain_events()
	var sprite: Hd2dIndexedSprite = view.sprites[0]
	if sprite == null or not sprite.has_state(_state):
		push_error("人物 %d 没有单挑素材 %s" % [_person, _state])
		ToolQuit.quit(self, 1)
		return
	for frame: int in 30:
		await process_frame
	sprite.set_process(false)
	sprite.speed = 1.0
	# 剑影（DuelSwordTrail）与精灵同步逐输出帧推进。
	var trail: DuelSwordTrail = sprite.get_node_or_null("SwordTrail") as DuelSwordTrail
	if trail != null:
		trail.set_process(false)
	sprite.play(_state)
	var area: Rect2i = Rect2i(view.board.get_global_rect())
	var count: int = 0
	while true:
		await process_frame
		await process_frame
		var image: Image = root.get_texture().get_image().get_region(area)
		image.save_png(_output.path_join("%s_%03d.png" % [_state, count]))
		count += 1
		if not sprite.is_playing():
			break
		sprite.advance(1.0 / 24.0)
		if trail != null:
			trail.advance(1.0 / 24.0)
	print(
		(
			"NK2_DUEL_SPRITE frames=%d video_bytes=%d memory_bytes=%d area=%s"
			% [count, sprite.video_bytes(), sprite.memory_bytes(), area]
		)
	)
	main.combat_host.clear()
	ToolQuit.quit(self, 0)


func _event(kind: StringName, data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message
