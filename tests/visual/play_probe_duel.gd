# 验收：无（RC30 单挑档 duel_pirate 的逐步截图；非 GUT，带窗口运行）
# 读档后照《说明.md》的步骤走到正式单挑，每步截一张：指令 → “战斗” → 选海盗 → 人物窗“是” → 海战里旗舰开到敌旗舰
# 旁边 → “攻击”点敌旗舰（贴着即接舷）→ 单挑卡答“是” → 进入单挑。我方其余船每回合“待机”。
# 单挑新手引导看偏好 duel_tutorial_seen，不在存档里；本夹具关掉引导，只拍正式单挑。日志行 NK2_PROBE_DUEL。
# 用法：godot --path . -s res://tests/visual/play_probe_duel.gd -- --ui-skin=hd
#   --save <slot_10.json> --outpath <目录> --data <内容目录>
extends SceneTree

const STORE: String = "user://probe_duel"
const SLOT: String = "slot_10"
## 指令菜单（sea.menu28）第 3 项“战斗”。
const COMMAND_BATTLE: int = 2
const PIRATE_NATION: int = 6
const LIMIT_SECONDS: float = 300.0


class TestPlatform:
	extends DesktopPlatformServices

	func storage() -> SaveBackend:
		return UserDirSaveBackend.new("user://probe_duel")


var _save: String = ""
var _output: String = ""
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _size: Vector2i = Vector2i(1280, 720)
var _main: GameMain
var _shots: Dictionary = {}
var _enemy: int = -1
var _last_step: Vector2i = Vector2i(-1, -1)
var _stalled: bool = false


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
				index += 2
			"--data":
				_data = value
				index += 2
			"--save":
				_save = value
				index += 2
			_:
				index += 1
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STORE))
	DirAccess.make_dir_recursive_absolute(_output)
	var copy: FileAccess = FileAccess.open(STORE.path_join(SLOT + ".json"), FileAccess.WRITE)
	copy.store_buffer(FileAccess.get_file_as_bytes(_save))
	copy.close()
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(_size)
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.views = ViewSet.new()
	_main.platform = TestPlatform.new()
	if not _data.is_empty():
		_main.content_directory = _data
	_main.injected_data = GameData.load_from(_main.content_directory)
	root.add_child(_main)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	await _answer(&"app.title", 0)
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(_main.session, true)
	var slot: int = -1
	for row: int in menu.slots.size():
		if menu.slots[row].slot == SLOT:
			slot = row
	await _answer(menu.id, slot)
	await _answer(&"confirm", 1)
	var elapsed: float = 0.0
	while elapsed < LIMIT_SECONDS:
		await create_timer(0.25).timeout
		elapsed += 0.25
		if is_equal_approx(fmod(elapsed, 2.0), 0.0):
			_log_state(elapsed)
		var done: int = await _tick()
		if done >= 0:
			ToolQuit.quit(self, done)
			return
	print(
		"NK2_PROBE_DUEL 超时（%d 秒）menu=%s kind=%s" % [LIMIT_SECONDS, _main.ui.menu_id, _main.ui._kind]
	)
	_shot("99_timeout")
	ToolQuit.quit(self, 1)


## 看当前画面停在哪一步并作答；进入单挑返回 0，出错返回 1，其余返回 -1 继续。
func _tick() -> int:
	var interaction: GameInteraction = _main.interaction
	var duel: Node = interaction.duel_view as Node
	if duel != null and duel.is_inside_tree():
		await create_timer(2.0).timeout
		_shot("09_duel")
		return 0
	var ui: GameUi = _main.ui
	if ui.duel_challenge.visible and ui.active:
		_once("08_challenge")
		ui.submit(Choice.answer(1))
		return -1
	if ui.active:
		return _ui_tick(ui)
	# 对白框（开战前提督喊话等）：截一张，按“继续”的同一入口推进。
	if interaction.text_box != null and interaction.text_box.active:
		_once("04b_dialog")
		print("NK2_PROBE_DUEL 对白：继续 %s" % interaction.text_box.rendered.replace("\n", " "))
		interaction.text_box.advance()
		return -1
	var battle: Hd2dBattleView = interaction.battle_view as Hd2dBattleView
	if battle != null and battle.is_inside_tree() and battle._battle != null:
		_battle_tick(battle)
		return -1
	var sea: Hd2dSeaView = interaction.sea_view as Hd2dSeaView
	if sea != null and sea.controls != null and sea.presented and not _shots.has("01_loaded"):
		await create_timer(2.0).timeout
		_once("01_loaded")
		# 停船时海上每拍只在一帧内等输入，按侧栏按钮同一入口排队，下次等输入时提交“指令”。
		sea.controls.queue_command(&"command", 0)
	return -1


## 界面菜单与确认框：指令“战斗”、选目标、人物窗“是”；别的提示按“继续”答并记下。
func _ui_tick(ui: GameUi) -> int:
	match ui.menu_id:
		&"sea.menu28":
			_once("02_command")
			ui.submit(Choice.answer(COMMAND_BATTLE))
			return -1
		&"sea.attack.target":
			_once("03_target")
			ui.submit(Choice.answer(_target_index()))
			return -1
	if ui._kind == &"confirm" and _shots.has("05_battle"):
		print("NK2_PROBE_DUEL 海战中确认框 menu=%s，答是" % ui.menu_id)
		_once("06b_confirm")
		ui.submit(Choice.answer(1))
		return -1
	if ui._kind == &"confirm":
		_once("04_person")
		ui.submit(Choice.answer(1))
		return -1
	# 其余（文字提示、等键）按“继续”答，照实记下，截一张备查。
	print("NK2_PROBE_DUEL 继续 menu=%s kind=%s" % [ui.menu_id, ui._kind])
	_once("other_%s_%s" % [ui.menu_id, ui._kind])
	ui.submit(Choice.answer(0))
	return -1


func _battle_tick(view: Hd2dBattleView) -> void:
	if view._pick != null and not view.overlay.paused:
		var target: BattleUnit = _enemy_flagship(view)
		_once("07_attack_pick")
		print("NK2_PROBE_DUEL 选敌旗舰 %s" % target.position)
		# 敌旗舰不在攻击范围（移动后自动进的选目标）时按“取消”的同一入口退出。
		if not view.select_map_cell(target.position):
			print("NK2_PROBE_DUEL 敌旗舰不可选，取消选目标")
			view._selected(&"cancel", 0)
		return
	if view._spec == null or not view.is_menu_waiting():
		return
	_once("05_battle")
	var own: BattleUnit = _own_flagship(view)
	var foe: BattleUnit = _enemy_flagship(view)
	var adjacent: bool = CombatGeometry.distance(own.position, foe.position) <= 1
	match view._spec.id:
		&"combat.command":
			_command(view, own, adjacent)
		&"combat.move":
			_move(view, own, foe, adjacent)
		&"combat.turn":
			view.submit_command(&"turn", _turn_toward(view._spec, own, foe))
		_:
			print("NK2_PROBE_DUEL 海战未处理的输入 %s，取消" % view._spec.id)
			view.submit_command(&"cancel", 0)


## 指令菜单：轮到僚船就待机；旗舰贴着敌旗舰就攻击，否则移动。
func _command(view: Hd2dBattleView, own: BattleUnit, adjacent: bool) -> void:
	var acting: BattleUnit = null
	for unit: BattleUnit in view.units:
		if unit.id() == view._spec.unit_uid:
			acting = unit
	if acting != own:
		view.submit_command(&"wait", 0)
	elif adjacent:
		_once("06_adjacent")
		view.submit_command(&"attack", 0)
	else:
		_last_step = Vector2i(-1, -1)
		_stalled = false
		view.submit_command(&"move", 0)


## 移动：每步朝敌旗舰靠近一格；贴上、走不动或原地不动时确定。
func _move(view: Hd2dBattleView, own: BattleUnit, foe: BattleUnit, adjacent: bool) -> void:
	if adjacent or _stalled or own.position == _last_step:
		view.submit_command(&"commit", 0)
		return
	var best: int = -1
	var gap: int = CombatGeometry.distance(own.position, foe.position)
	for direction: int in 6:
		var reach: int = CombatGeometry.distance(
			CombatGeometry.neighbor(own.position, direction), foe.position
		)
		if reach < gap:
			gap = reach
			best = direction
	_last_step = own.position
	if best < 0 or not view.submit_command(&"step", best):
		_stalled = true


## 前方走不了时先转向：两个相邻方向里挑朝敌旗舰更近的一个。
func _turn_toward(spec: BattleInputSpec, own: BattleUnit, foe: BattleUnit) -> int:
	var pick: int = spec.options[0].value
	var nearest: int = 9999
	for option: MenuOption in spec.options:
		var reach: int = CombatGeometry.distance(
			CombatGeometry.neighbor(own.position, option.value), foe.position
		)
		if reach < nearest:
			nearest = reach
			pick = option.value
	return pick


func _own_flagship(view: Hd2dBattleView) -> BattleUnit:
	for side: BattleSide in view._battle.sides:
		if side.is_player and not side.units.is_empty():
			return side.units[0]
	return null


func _enemy_flagship(view: Hd2dBattleView) -> BattleUnit:
	for side: BattleSide in view._battle.sides:
		if side.fleet_uid == _enemy and not side.units.is_empty():
			return side.units[0]
	return null


## 攻击目标列表里的海盗（相邻一格、提督国籍 6）。
func _target_index() -> int:
	var state: GameState = _main.session.ctx.state
	var player: Fleet = state.player_fleet()
	var fleets: Array[Fleet] = SeaAttackRules.candidates(state)
	for index: int in fleets.size():
		var fleet: Fleet = fleets[index]
		var admiral: Person = state.person(fleet.admiral_id)
		var gap: int = maxi(
			absi(fleet.world_x - player.world_x), absi(fleet.world_y - player.world_y)
		)
		if admiral != null and admiral.nation_id == PIRATE_NATION and gap <= 1:
			_enemy = fleet.uid
			# 单挑新手引导看偏好，不在存档里；只拍正式单挑。
			(_main.session.ctx.services.combat as CombatService).deck_tutorial = false
			print("NK2_PROBE_DUEL 目标 %d uid=%d" % [index, fleet.uid])
			return index
	return -1


func _once(name: String) -> void:
	if not _shots.has(name):
		_shots[name] = true
		_shot(name)


func _shot(name: String) -> void:
	RenderingServer.force_draw(false)
	var path: String = _output.path_join(name + ".png")
	var error: Error = root.get_texture().get_image().save_png(path)
	print("NK2_PROBE_DUEL shot %s %s" % [path, error])


## 等界面停在 menu（菜单编号，或 &"confirm" 表示确认框）上，再按点按钮的同一入口 submit 应答 value；最多等 30 秒。
func _answer(menu: StringName, value: int) -> void:
	for wait: int in 60:
		await create_timer(0.5).timeout
		var ui: GameUi = _main.ui
		if ui.active and (ui.menu_id == menu or ui._kind == menu):
			ui.submit(Choice.answer(value))
			return
	print("NK2_PROBE_DUEL 等不到 %s（menu_id=%s kind=%s）" % [menu, _main.ui.menu_id, _main.ui._kind])


## 每 2 秒记一次停在哪：阶段、界面、海战视图（卡住时据此定位）。
func _log_state(elapsed: float) -> void:
	var ui: GameUi = _main.ui
	var battle: Hd2dBattleView = _main.interaction.battle_view as Hd2dBattleView
	var battle_text: String = "无"
	if battle != null:
		battle_text = (
			"在树=%s 战斗=%s 选格=%s 菜单等待=%s"
			% [
				battle.is_inside_tree(),
				battle._battle != null,
				battle._pick != null,
				battle._spec != null and battle.is_menu_waiting()
			]
		)
	print(
		(
			"NK2_PROBE_STATE %.0fs 阶段=%s 界面=%s/%s/%s 海战=%s"
			% [elapsed, _main.session.phase, ui.active, ui.menu_id, ui._kind, battle_text]
		)
	)
