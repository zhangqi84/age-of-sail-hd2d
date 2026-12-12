# 验收：无（docs/art/hd2d-duel-clash.md C12 奥义卡框角标、C13 奥义特写的实机整屏截图夹具；非 GUT，带窗口运行）。
# 和游戏里一样起 GameMain、按 HD-2D 视图开甲板单挑：若昂对 BOSS 安东尼奥·卡恩（人物 60，专属卡毒刃、影步）。
# 在同一场景上依次摆六位主角的奥义特写（暗牌交锋界面 11-19 退役，原先先拍的“BOSS 战选牌”一张已去掉）。
# 用法：godot --path . -s res://tests/visual/capture_duel_ult_scene.gd --
#   --outpath <目录> [--data <数据目录>] [--size <宽>x<高>，默认 1920x1080（规划 C3 窄窗对照）] [--peek]
extends SceneTree

const PLAYER: int = 0
const BOSS: int = 60
const ULTS: Dictionary = {
	&"joao": &"j_ult",
	&"catalina": &"c_ult",
	&"otto": &"o_ult",
	&"pietro": &"p_ult",
	&"ali": &"a_ult",
	&"ernst": &"e_ult",
}

var _output: String
var _data: String = "res://data"
var _size: Vector2i = Vector2i(1920, 1080)
var _peek: bool = false


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("duel-ult")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size() - 1:
		match args[index]:
			"--outpath":
				_output = args[index + 1]
			"--data":
				_data = args[index + 1]
			"--size":
				var parts: PackedStringArray = args[index + 1].split("x")
				_size = Vector2i(parts[0].to_int(), parts[1].to_int())
	_peek = args.has("--peek")
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	if _peek:
		# 整窗放屏外 macOS 会把进程停住；留 40 像素在主屏右下角（同 capture_hd2d_battle）。
		var screen: int = DisplayServer.get_primary_screen()
		var corner: Vector2i = (
			DisplayServer.screen_get_position(screen) + DisplayServer.screen_get_size(screen)
		)
		DisplayServer.window_set_position(corner - Vector2i(40, 40))
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = Hd2dStage.TIER_HIGH
	var battle_session: BattleSession = CombatFixture.session([], func(_m: String) -> void: pass)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var owner: GameSession = GameSession.new(
		battle_session.ctx.data,
		ScriptedInteraction.new([], func(_m: String) -> void: pass),
		battle_session.ctx.events
	)
	owner.ctx = battle_session.ctx
	var art: ArtResolver = ArtResolver.new(_data, "res://content/art")
	main.combat_host.configure(owner, main.interaction, main.ui, art)
	main.ui.visible = false
	if main.presentation.title_screen != null:
		main.presentation.title_screen.visible = false
	main.combat_host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": PLAYER, "opponent_id": BOSS, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
	await view.drain_events()
	var hud: HdDuelHud = view.hud
	var heading: String = hud.label(TextRef.ui("duel.ult.title"))
	for person: StringName in ULTS:
		var card: StringName = ULTS[person]
		hud.ult.show_frame(person, heading, hud.label(TextRef.ui("duel.card.%s.name" % card)))
		await _shot("ult_%s_scene" % person)
	ToolQuit.quit(self, 0)


func _shot(label: String) -> void:
	for frame: int in 30:
		await process_frame
	var image: Image = root.get_texture().get_image()
	var path: String = _output.path_join(label + ".png")
	image.save_png(path)
	print("NK2_ULT_SHOT %s size=%s path=%s" % [label, image.get_size(), path])


func _event(kind: StringName, data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message
