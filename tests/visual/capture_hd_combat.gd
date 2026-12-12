# 验收：无（ui-hd2d.md §6.8、§6.9 HD 海战、单挑面板的整屏截图夹具；非 GUT，带窗口运行）。
# 面板按只读状态画，不进真实战斗：底下垫纯色海面，只核对面板版式、字号与选中样式。用法：
# godot --path . -s res://tests/visual/capture_hd_combat.gd -- --outpath <目录>
#   [--sizes 1920x1080,2560x1440]
extends SceneTree

const SEA: Color = Color("2f5873")
## 海战指令按 CommandRules.ACTIONS 顺序取原版指令名（界面文本源里的 combat.action.* 不全时用这一组）。
const ACTION_NAMES: Dictionary = {
	&"move": "移动",
	&"attack": "攻击",
	&"information": "情报",
	&"signal": "信号",
	&"orders": "命令",
	&"wait": "待机",
	&"item": "道具",
	&"retreat": "撤退",
}

var _output: String
var _sizes: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(2560, 1440)]
var _text: TextService


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("hd-combat")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--sizes":
				_sizes.clear()
				for size: String in value.split(","):
					_sizes.append(
						Vector2i(size.get_slice("x", 0).to_int(), size.get_slice("x", 1).to_int())
					)
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	for size: Vector2i in _sizes:
		root.size = size
		UiScale.configure(1.0, 100, Vector2(size))
		var art: ArtResolver = ArtResolver.new()
		var theme: Theme = Theme.new()
		UiSkin.apply(theme, art)
		var backdrop: ColorRect = ColorRect.new()
		backdrop.color = SEA
		backdrop.size = Vector2(size)
		root.add_child(backdrop)
		var battle: HdBattleHud = HdBattleHud.new()
		root.add_child(battle)
		battle.setup(art, theme, _label, 5)
		battle.show_state(_battle_state())
		await _shot("battle_%dx%d" % [size.x, size.y])
		battle.queue_free()
		var duel: HdDuelHud = HdDuelHud.new()
		root.add_child(duel)
		duel.setup(art, theme, _label, 6)
		duel.show_state(_duel_state())
		await _shot("duel_%dx%d" % [size.x, size.y])
		duel.queue_free()
		backdrop.queue_free()
		await process_frame
	quit()


func _shot(label: String) -> void:
	for frame: int in 20:
		await process_frame
	var image: Image = root.get_texture().get_image()
	var path: String = _output.path_join(label + ".png")
	image.save_png(path)
	print("NK2_HD_SHOT %s size=%s path=%s" % [label, image.get_size(), path])


func _label(ref: TextRef) -> String:
	if _text == null:
		var raw: Dictionary = JSON.parse_string(
			PackFiles.read_text("res://content/text/ui/zh_hans.json")
		)
		_text = TextService.new()
		_text._packages = {"zh_Hans": raw["entries"]}
	return _text.plain(ref)


func _battle_state() -> BattleHudState:
	var state: BattleHudState = BattleHudState.new()
	state.round = 3
	state.wind_direction = 1
	state.wind_strength = 4
	state.own_ships = 3
	state.enemy_ships = 2
	state.own = _unit("圣玛丽亚号", 62, 80)
	state.enemy = _unit("黑鹰号", 30, 80)
	state.message = "炮击命中，敌舰耐久 -12"
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = &"combat.command"
	for index: int in CommandRules.ACTIONS.size():
		var action: StringName = CommandRules.ACTIONS[index]
		var caption: String = ACTION_NAMES.get(action, String(action))
		menu.options.append(CombatHudOption.make(caption, action, index))
	state.menu = menu
	return state


func _unit(display_name: String, durability: int, maximum: int) -> CombatHudUnit:
	var unit: CombatHudUnit = CombatHudUnit.new()
	unit.display_name = display_name
	unit.durability = durability
	unit.max_durability = maximum
	unit.crew = 48
	unit.max_crew = 60
	unit.cannons = 12
	return unit


func _duel_state() -> DuelHudState:
	var state: DuelHudState = DuelHudState.new()
	state.exchange = 3
	state.max_exchanges = 10
	state.player = _side("若昂", 86)
	state.opponent = _side("罗伯托", 54)
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = &"duel.attack"
	# 原版单挑攻方三项（MAIN 0x473A8），带对齐空格。
	var captions: Array[String] = ["劈  刺", "横  斩", "力  劈"]
	for index: int in captions.size():
		menu.options.append(CombatHudOption.make(captions[index], &"choice", index))
	state.menu = menu
	return state


func _side(display_name: String, value: int) -> DuelHudSide:
	var side: DuelHudSide = DuelHudSide.new()
	side.display_name = display_name
	side.value = value
	side.max_value = 100
	return side
