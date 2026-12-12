# 验收：无（hd2d.md §11.4 V5 截图夹具；非 GUT，带窗口运行）。用真实内容、真实美术与真实组合根，经 ViewSet 进入
# HD-2D 海战，构造一场近岸海战（我方 3 艘、敌方 3 艘，船型、朝向、耐久各不相同），拍下令、炮击选格、炮击、
# 接舷、沉没几张。战场地形按世界位置采样（与 core 同一采样器），只为截图，另用一个独立随机流，不进游戏状态。
# 用法：
# godot --path . -s res://tests/visual/capture_hd2d_battle.gd -- --outpath <目录> --data <内容目录>
#   [--tier high] [--size 1920x1080] [--world 118,358]（战场所在世界格）
#   [--variants <json>]：比较方案。文件为 [{"name": 名, "override": {段: {键: 值}}}]，逐个盖到 battle.json 上
#   重建战场，各拍一张不开菜单的画面（variant_<名>.png），不拍其余几张。
#   [--land-side north|south|west]：找陆地在战场北边（画面上方）、南边是开阔海面的海岸（构图接近效果图第 4 轮）；
#   south、west 同理（对照南、西两张海岸绘制图）。不给时找陆地约占四分之一到一半的海岸。
#   [--vram <json>]：战场搭好后把 RenderingServer.texture_debug_usage() 按字节排序写出（显存拆分用），然后照常拍。
#   [--bearings]：RC-227 方位箭头：敌舰全部挪到视窗外不同方向，拍下令和炮击演出后的两张，不拍其余几张。
#   [--allies]：RC-270 友军援军：第 3 边（与玩家同阵营）加两艘援军，拍下令一张（顶栏舰数、底圈三色）。
#   [--attack-base]：海战子层原型底图：选目标状态，射程内 3 艘敌船（1 艘紧贴旗舰）、射程外 1 艘、两艘友军，
#   拍 battle_attack_base，再拍悬停炮击、悬停接舷、点到空格三张（A2 第 1～4 帧）。
#   [--challenge]：A2 第 13～15 帧单挑卡（我方发起、门没过、敌方发起）各拍一张，盖在下令画面上。
#   [--a2 帧名]：A2 海战子层 skip 05、signal 06、orders 08、items 09、retreat 11/12、detail 16、fleets 17。
#   [--viewport x,y]：规则视窗左上角放到这一格（默认以我方旗舰居中）。
#   [--peek]：窗口留一角在主屏右下（拍图不抢屏、不被挂起）。
#   [--percent 125]：界面倍率（偏好里的 80/90/100/125/150），规划 C3 多倍率对照用；不给时 100。
#   [--particles off]：从第一场起就关掉粒子版特效（battle.json shot.particles = false），#544 退出泄漏对照用。
extends SceneTree

var _output: String
var _tier: String = "high"
var _size: Vector2i = Vector2i(1920, 1080)
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _world: Vector2i = Vector2i(118, 358)
## 规则视窗左上角（战场格）；不给时照游戏以我方旗舰居中。RC-308 用它把镜头放到对岸那一角。
var _viewport_at: Vector2i = Vector2i(-1, -1)
var _variants: String = ""
var _percent: int = 100
var _vram: String = ""
var _land_side: String = ""
var _particles: bool = true
var _bearings: bool = false
var _allies: bool = false
var _attack_base: bool = false
var _challenge: bool = false
var _a2: String = ""
## 窗口留一角在主屏右下（整窗放屏外会停帧、截旧帧）。
var _peek: bool = false
var _main: GameMain


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("hd2d-battle-shots")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
			"--tier":
				_tier = value
			"--variants":
				_variants = value
			"--vram":
				_vram = value
			"--land-side":
				_land_side = value
			"--particles":
				_particles = value != "off"
			"--bearings":
				_bearings = value != "off"
			"--allies":
				_allies = value != "off"
			"--a2":
				_a2 = value
			"--challenge":
				_challenge = true
				index -= 1
			"--peek":
				_peek = true
				index -= 1
			"--attack-base":
				_attack_base = true
				_allies = true
				index -= 1
			"--viewport":
				_viewport_at = Vector2i(
					value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int()
				)
			"--world":
				_world = Vector2i(
					value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int()
				)
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--percent":
				_percent = value.to_int()
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(_size)
	_peek_corner()
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	if not _particles:
		Hd2dBattleView.desc_override = {"shot": {"particles": false}}
	if not _data.is_empty():
		main.content_directory = _data
	var data: GameData = GameData.load_from(main.content_directory)
	main.injected_data = data
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(message: String) -> void: push_error(message)
	)
	# HD 皮肤要在组合根建界面主题前设好（与 --ui-skin=hd 启动一致）：宿主挂上线 4 的海战面板
	# （ui-hd2d.md §6.8），面板用 HD 主题，偏好入口收成齿轮。
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	_peek_corner()
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(_tier, Hd2dStage.TIER_HIGH)
	if _percent != 100:
		UiScale.configure(UiScale.detected_device(), _percent, Vector2(_size))
		UiScale.announce()
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	session.ctx.state.world.current_port_id = -1
	var battle: BattleState = _battle(session, data)
	var combat: CombatService = session.ctx.services.combat
	combat._battle = battle
	main.combat_host.configure(
		session, main.interaction, main.ui, ArtResolver.new(main.content_directory)
	)
	main.combat_host.on_event(_event(&"combat.started", {}))
	# 演出按 1 倍速拍（偏好里的动画速度可能更快）。
	main.combat_host.speed = 1.0
	var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
	await view.terrain.wait_built()
	var mine: Array[BattleUnit] = battle.sides[0].units
	var theirs: Array[BattleUnit] = battle.sides[1].units
	_main = main
	if not _vram.is_empty():
		for frame: int in 30:
			await process_frame
		_dump_vram(_vram)
	if not _variants.is_empty():
		await _shoot_variants(main, battle)
		ToolQuit.quit(self, 0)
		return
	if _attack_base:
		view._selected_uid = mine[0].id()
		var targets: MapPickSpec = MapPickSpec.new()
		targets.id = &"combat.attack"
		var fire: BattleUnit = null
		var board: BattleUnit = null
		for unit: BattleUnit in theirs:
			if AiRules.can_attack(mine[0], unit):
				targets.options.append(MenuOption.make(unit.id(), TextRef.ui("common.yes")))
				var near: bool = CombatGeometry.distance(mine[0].position, unit.position) == 1
				board = unit if near else board
				fire = unit if not near and fire == null else fire
		var aim: Callable = func() -> void: await view.pick_on_map(targets)
		aim.call()
		await _shot("battle_attack_base")
		# A2 第 2、3、4 帧：悬停炮击目标、悬停接舷目标、点到空格。
		for pair: Array in [["battle_attack_fire", fire], ["battle_attack_board", board]]:
			var aimed: BattleUnit = pair[1]
			var shot_name: String = pair[0]
			if aimed != null:
				view._set_cursor(aimed.position)
				await _shot(shot_name)
		view._set_cursor(mine[0].position + Vector2i(0, 3))
		view.select_map_cell(mine[0].position + Vector2i(0, 3))
		# 红叉只闪 0.45 秒，拍图要等几十帧：拍前再亮一次，拍的就是闪的那一下。
		var flashing: Hd2dBattleTargetPick = view.get(&"_targets")
		var token: int = flashing.get(&"_token")
		flashing.set(&"_token", token + 1)
		view.grid.set_cursor_style(BattleGrid.CURSOR_BLOCKED)
		await _shot("battle_attack_reject")
		main.combat_host.clear()
		ToolQuit.quit(self, 0)
		return
	if _allies:
		var order: BattleInputSpec = BattleInputSpec.new()
		order.id = &"combat.command"
		order.unit_uid = mine[0].id()
		order.options = CommandRules.options(battle, mine[0], battle.viewport, false)
		var request: Callable = func() -> void: await view.request_input(order)
		request.call()
		await _shot("battle_allies_%s" % _tier)
		main.combat_host.clear()
		ToolQuit.quit(self, 0)
		return
	if not _a2.is_empty():
		await CaptureHd2dBattleA2.new(self, main, battle).shoot(_a2)
		main.combat_host.clear()
		ToolQuit.quit(self, 0)
		return
	if _challenge:
		await _shoot_challenge(main, session, battle)
		main.combat_host.clear()
		ToolQuit.quit(self, 0)
		return
	if _bearings:
		await _shoot_bearings(view, battle)
		main.combat_host.clear()
		ToolQuit.quit(self, 0)
		return
	# 1. 下令：光标在正在下令的旗舰上。
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = mine[0].id()
	spec.options = CommandRules.options(battle, mine[0], battle.viewport, false)
	var ask: Callable = func() -> void: await view.request_input(spec)
	ask.call()
	await _shot("battle_command_%s" % _tier)
	view._selected(&"cancel", 0)
	# 2. 炮击选格：射程与目标。
	view._selected_uid = mine[0].id()
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.attack"
	for unit: BattleUnit in theirs:
		pick.options.append(MenuOption.make(unit.id(), TextRef.ui("common.yes")))
	var choose: Callable = func() -> void: await view.pick_on_map(pick)
	choose.call()
	await _shot("battle_attack_%s" % _tier)
	view.picked.emit(Choice.cancel())
	await process_frame
	# 3. 炮击：一发命中、一发落水，拍弹道与火光。
	main.combat_host.on_event(
		_event(&"combat.shot", {"attacker": mine[0].id(), "target": theirs[0].id(), "damage": 6})
	)
	main.combat_host.on_event(
		_event(&"combat.shot", {"attacker": theirs[1].id(), "target": mine[1].id(), "damage": 0})
	)
	view.drain_events()
	await _wait(0.32)
	await _capture("battle_shot_%s" % _tier)
	while view._draining:
		await process_frame
	# 4. 接舷。
	main.combat_host.on_event(
		_event(&"combat.boarded", {"attacker": mine[2].id(), "target": theirs[2].id()})
	)
	view.drain_events()
	await _wait(0.55)
	await _capture("battle_boarding_%s" % _tier)
	while view._draining:
		await process_frame
	# 5. 沉没：敌方 0 号沉没。
	theirs[0].durability = 0
	main.combat_host.on_event(_event(&"combat.ship_sunk", {"id": theirs[0].id()}))
	view.drain_events()
	await _wait(0.6)
	await _capture("battle_sink_%s" % _tier)
	while view._draining:
		await process_frame
	main.combat_host.clear()
	# 6. 25 种船型一览：同一朝向排成 5×5，每隔一列一行一艘，核对最小的船也看得清（一船约一格）。
	for frame: int in 4:
		await process_frame
	combat._battle = _fleet_sheet(session, battle)
	main.combat_host.on_event(_event(&"combat.started", {}))
	view = main.combat_host.battle as Hd2dBattleView
	await view.terrain.wait_built()
	await _shot("battle_ships_%s" % _tier)
	main.combat_host.clear()
	ToolQuit.quit(self, 0)


## 两个方向：两艘在视窗左上外（并成一个“2”）、一艘在右下外。下令菜单开着和收起各拍一张。
## A2 第 13～15 帧：下令画面上盖单挑卡（我方旗舰接舷敌方旗舰）。敌船长取敌旗舰船长，没有时借人物 9。
func _shoot_challenge(main: GameMain, session: GameSession, battle: BattleState) -> void:
	var view: Hd2dBattleView = main_view()
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = battle.sides[0].units[0].id()
	spec.options = CommandRules.options(battle, battle.sides[0].units[0], battle.viewport, false)
	var order: Callable = func() -> void: await view.request_input(spec)
	order.call()
	await _wait(0.5)
	var state: GameState = session.ctx.state
	var hero: Person = state.person(state.player.hero_id)
	var foe: Person = state.person(battle.sides[1].units[0].captain_id)
	if foe == null or foe == hero:
		foe = state.person(9)
	var cards: Array = [
		["challenge_ask", DuelChallengeCard.offer(hero, foe)],
		["challenge_blocked", DuelChallengeCard.blocked(hero, foe, CombatText.message(771))],
		["challenge_called", DuelChallengeCard.challenged(hero, foe)],
	]
	for pair: Array in cards:
		var card: DuelChallengeCard = pair[1]
		var show: Callable = func() -> void: await main.ui.choose(card)
		show.call()
		await _wait(0.3)
		await _capture(str(pair[0]))
		if main.ui.duel_challenge.visible:
			main.ui.submit(Choice.answer(0))
		await _wait(0.2)


func _shoot_bearings(view: Hd2dBattleView, battle: BattleState) -> void:
	var mine: BattleUnit = battle.sides[0].units[0]
	var theirs: Array[BattleUnit] = battle.sides[1].units
	var box: Rect2i = battle.viewport
	theirs[0].position = box.position + Vector2i(-6, -3)
	theirs[1].position = box.position + Vector2i(-7, -3)
	theirs[2].position = box.end + Vector2i(5, 3)
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = mine.id()
	spec.options = CommandRules.options(battle, mine, battle.viewport, false)
	var ask: Callable = func() -> void: await view.request_input(spec)
	ask.call()
	# 等菜单打开时的画面过渡走完，服务器忙时按帧等不够。
	await _wait(3.0)
	await _shot("battle_bearings_menu")
	print("NK2_BEARINGS marks=%d" % view.bearings.marks.size())
	view._selected(&"cancel", 0)
	await process_frame
	await _shoot_submenus(view, mine)
	await _shoot_move_marks(view, battle, mine)
	view.refresh()
	await _shot("battle_bearings_idle")


## 移动格子（金线海图）：范围和路径取真实 MovePlan；夹具船长没有数据时用固定属性。
func _shoot_move_marks(view: Hd2dBattleView, battle: BattleState, mine: BattleUnit) -> void:
	var stats: CombatStats = CombatStats.for_captain(view.session.ctx.state, mine.captain_id)
	if stats == null:
		stats = CombatStats.new()
		stats.seamanship = 60
		stats.nav_level = 5
	mine.charge = 60
	var plan: MovePlan = MovePlan.new(
		mine, battle.map, battle.wind_strength, battle.wind_direction, stats
	)
	var reach: Dictionary = plan.reach()
	var far: Vector2i = mine.position
	var best: int = 0
	for cell: Vector2i in reach:
		var steps: PackedByteArray = reach[cell]
		var bends: bool = steps.size() >= 2 and steps[0] != steps[steps.size() - 1]
		if bends and steps.size() >= best:
			best = steps.size()
			far = cell
	var move: BattleInputSpec = BattleInputSpec.new()
	move.id = &"combat.move"
	move.unit_uid = mine.id()
	view._clicks.on_preview(
		{"reach": reach, "reach_free": plan.reach(false), "count": 0, "point": mine.position}
	)
	var ask: Callable = func() -> void: await view.request_input(move)
	ask.call()
	await _wait(1.0)
	view._clicks.hover(view, far)
	await _wait(0.5)
	await _shot("battle_move_reach")
	var back: int = (mine.direction + 3) % 6
	var behind: Vector2i = CombatGeometry.neighbor(
		CombatGeometry.neighbor(CombatGeometry.neighbor(mine.position, back), back), back
	)
	view._clicks.hover(view, behind)
	await _wait(0.5)
	await _shot("battle_move_blocked")
	view.submit_command(&"cancel", 0)
	await process_frame
	# 落定：一步一个预览，和实际流程相同，船停到目的地等确定。
	view._clicks.target = far
	var route: PackedByteArray = reach[far]
	for direction: int in route:
		plan.append(direction)
		_main.combat_host.on_event(
			_event(
				&"combat.move_preview",
				{
					"point": plan.point,
					"direction": plan.direction,
					"budget": plan.remaining,
					"count": plan.count,
					"reach": plan.reach(),
					"reach_free": plan.reach(false)
				}
			)
		)
	ask.call()
	await _wait(1.0)
	await _shot("battle_move_planned")
	view.submit_command(&"cancel", 0)
	await process_frame
	view.unit_layer.clear_previews()
	view._clicks.reset()
	view.grid.clear_marks()


## 指令菜单第 1 款的三种子菜单：移动九行、转向三行、选格两行。
func _shoot_submenus(view: Hd2dBattleView, mine: BattleUnit) -> void:
	view._selected_uid = mine.id()
	var move: BattleInputSpec = BattleInputSpec.new()
	move.id = &"combat.move"
	move.unit_uid = mine.id()
	var ask_move: Callable = func() -> void: await view.request_input(move)
	ask_move.call()
	await _wait(1.0)
	await _shot("battle_menu_move")
	view.submit_command(&"cancel", 0)
	await process_frame
	var turn: BattleInputSpec = BattleInputSpec.new()
	turn.id = &"combat.turn"
	turn.unit_uid = mine.id()
	for delta: int in [-1, 1]:
		var value: int = posmod(mine.direction + delta, 6)
		turn.options.append(MenuOption.make(value, TextRef.ui("common.yes")))
	var ask_turn: Callable = func() -> void: await view.request_input(turn)
	ask_turn.call()
	await _wait(1.0)
	await _shot("battle_menu_turn")
	view._selected(&"cancel", 0)
	await process_frame
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.attack"
	pick.options.append(MenuOption.make(mine.id(), TextRef.ui("common.yes")))
	var choose: Callable = func() -> void: await view.pick_on_map(pick)
	choose.call()
	await _wait(1.0)
	await _shot("battle_menu_pick")
	view.picked.emit(Choice.cancel())
	await process_frame


func _shoot_variants(main: GameMain, battle: BattleState) -> void:
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(_variants))
	if not parsed is Array:
		push_error("variants 文件不是数组：" + _variants)
		return
	var rows: Array = parsed
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var entry: Dictionary = row
		var override: Dictionary = entry.get("override", {})
		Hd2dBattleView.desc_override = override
		main.combat_host.on_event(_event(&"combat.started", {}))
		var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
		await view.terrain.wait_built()
		var name: String = entry.get("name", "x")
		var terrain: BattleTerrain = view.terrain
		print(
			(
				(
					"NK2_HD2D_LAND %s paint=%s variant=%s sea_leaks=%d"
					+ " town=%d town_limit=%.2f cliffs=%d rejected=%s"
				)
				% [
					name,
					terrain.paint.chosen if terrain.paint != null else "-",
					(
						"%d/%d" % [terrain.paint.variant_used, terrain.paint.variant]
						if terrain.paint != null
						else "-"
					),
					(
						BattleCoastPaint.sea_leaks(
							terrain,
							terrain.paint.signed_image,
							terrain.paint.hex_image,
							terrain.rule_classes
						)
						if terrain.paint != null and terrain.paint.painted
						else -1
					),
					terrain.town.count if terrain.town != null else -1,
					terrain.town_limit(),
					terrain.cliffs.segments if terrain.cliffs != null else -1,
					terrain.town.rejected if terrain.town != null else {},
				]
			)
		)
		var overlays: Array = entry.get("overlays", [])
		if overlays.is_empty():
			await _shot("variant_%s" % name)
		for overlay: Variant in overlays:
			var kind: String = overlay
			await _shoot_overlay(view, battle, kind, "variant_%s_%s" % [name, kind])
	Hd2dBattleView.desc_override = {}


## 比较方案的格子叠加：move 为旗舰下一步可去的六个邻格，attack 为炮击射程与目标，shot 为炮击特效，
## shot_seq 为炮击特效连拍（3 秒 15 张，拼 GIF 用）；fx_seq 为特效现状序列（给美术重做作参照）：炮口火光与炮烟、
## 着火冒烟、落水水花各连拍 6 张。
func _shoot_overlay(view: Hd2dBattleView, battle: BattleState, kind: String, label: String) -> void:
	var mine: BattleUnit = battle.sides[0].units[0]
	view._selected_uid = mine.id()
	if kind == "shot" or kind == "shot_seq" or kind == "fx_seq":
		# 炮击特效：我方 0 号打敌方 0 号（命中）、敌方 1 号打我方 1 号（落水），拍弹道与火光。
		var theirs: Array[BattleUnit] = battle.sides[1].units
		var ours: Array[BattleUnit] = battle.sides[0].units
		_main.combat_host.on_event(
			_event(
				&"combat.shot", {"attacker": ours[0].id(), "target": theirs[0].id(), "damage": 6}
			)
		)
		_main.combat_host.on_event(
			_event(
				&"combat.shot", {"attacker": theirs[1].id(), "target": ours[1].id(), "damage": 0}
			)
		)
		view.drain_events()
		if kind == "fx_seq":
			# 炮口火光、炮烟：开炮后每 0.06 秒一张；命中木屑与落水水花：炮弹落点约 0.5 秒后起每 0.1 秒一张；
			# 着火、冒烟（循环）：每 0.2 秒一张。
			for index: int in 6:
				await _wait(0.06)
				await _capture("%s_muzzle_%02d" % [label, index])
			for index: int in 6:
				await _wait(0.2)
				await _capture("%s_burning_%02d" % [label, index])
			while view._draining:
				await process_frame
			# 落水水花（单张序列帧，约 0.5 秒）：再打一发落水，等水花出现后每 0.08 秒一张。
			_main.combat_host.on_event(
				_event(
					&"combat.shot",
					{"attacker": theirs[1].id(), "target": ours[1].id(), "damage": 0}
				)
			)
			view.drain_events()
			var splash: Texture2D = view.fx.sheet("splash").get("texture")
			for frame: int in 240:
				if _has_sprite(view.fx, splash):
					break
				await process_frame
			for index: int in 6:
				await _capture("%s_splash_%02d" % [label, index])
				await _wait(0.08)
		elif kind == "shot_seq":
			# 连拍 3 秒（每 0.2 秒一张，共 15 张），拼 GIF 看烟火的动态。
			for index: int in 15:
				await _wait(0.2)
				await _capture("%s_%02d" % [label, index])
		else:
			await _wait(0.32)
			await _capture(label)
		while view._draining:
			await process_frame
	elif kind == "move":
		var spec: BattleInputSpec = BattleInputSpec.new()
		spec.id = &"combat.move"
		spec.unit_uid = mine.id()
		var ask: Callable = func() -> void: await view.request_input(spec)
		ask.call()
		await _shot(label)
		view._selected(&"cancel", 0)
	else:
		var pick: MapPickSpec = MapPickSpec.new()
		pick.id = &"combat.attack"
		for unit: BattleUnit in battle.sides[1].units:
			pick.options.append(MenuOption.make(unit.id(), TextRef.ui("common.yes")))
		var choose: Callable = func() -> void: await view.pick_on_map(pick)
		choose.call()
		await _shot(label)
		view.picked.emit(Choice.cancel())
	for frame: int in 3:
		await process_frame


## 显存拆分：遍历海战画面里所有材质用到的贴图（按 RID 去重），记路径、所属节点、尺寸与字节（含 mipmap）。
func _dump_vram(path: String) -> void:
	var view: Hd2dBattleView = main_view()
	var seen: Dictionary = {}
	var rows: Array[Dictionary] = []
	if view != null:
		_collect(view.board.stage, seen, rows)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["bytes"] > b["bytes"])
	var report: Dictionary = {
		"video_memory": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"texture_memory": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
		"buffer_memory": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),
		"textures": rows,
	}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, " ", false))
	file.close()


func main_view() -> Hd2dBattleView:
	return _main.combat_host.battle as Hd2dBattleView if _main != null else null


func _collect(node: Node, seen: Dictionary, rows: Array[Dictionary]) -> void:
	var materials: Array[Material] = []
	if node is GeometryInstance3D:
		var geometry: GeometryInstance3D = node
		materials.append(geometry.material_override)
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for surface: int in mesh.get_surface_count():
				materials.append(mesh.surface_get_material(surface))
		if node is MeshInstance3D:
			var instance: MeshInstance3D = node
			for surface: int in instance.get_surface_override_material_count():
				materials.append(instance.get_surface_override_material(surface))
	if node is SpriteBase3D and node is Sprite3D:
		_add_texture((node as Sprite3D).texture, node, "sprite", seen, rows)
	if node is CanvasItem and node is ColorRect:
		materials.append((node as ColorRect).material)
	for material: Material in materials:
		if material is ShaderMaterial:
			var shader_material: ShaderMaterial = material
			if shader_material.shader == null:
				continue
			for uniform: Dictionary in shader_material.shader.get_shader_uniform_list():
				var name: String = uniform["name"]
				var value: Variant = shader_material.get_shader_parameter(name)
				if value is Texture:
					var texture: Texture = value
					_add_texture(texture, node, name, seen, rows)
		elif material is BaseMaterial3D:
			var base: BaseMaterial3D = material
			for slot: int in BaseMaterial3D.TEXTURE_MAX:
				_add_texture(base.get_texture(slot), node, "slot%d" % slot, seen, rows)
	for child: Node in node.get_children():
		_collect(child, seen, rows)


func _add_texture(
	texture: Texture, owner: Node, slot: String, seen: Dictionary, rows: Array[Dictionary]
) -> void:
	if texture == null or seen.has(texture.get_rid()):
		return
	seen[texture.get_rid()] = true
	var bytes: int = 0
	var size: String = ""
	if texture is Texture2D:
		var flat: Texture2D = texture
		var image: Image = flat.get_image()
		bytes = image.get_data_size() if image != null else 0
		size = "%dx%d" % [flat.get_width(), flat.get_height()]
	elif texture is TextureLayered:
		var layered: TextureLayered = texture
		for layer: int in layered.get_layers():
			var image: Image = layered.get_layer_data(layer)
			bytes += image.get_data_size() if image != null else 0
		size = "%dx%dx%d" % [layered.get_width(), layered.get_height(), layered.get_layers()]
	(
		rows
		. append(
			{
				"path": texture.resource_path,
				"owner": str(owner.get_path()).get_file(),
				"slot": slot,
				"size": size,
				"bytes": bytes,
			}
		)
	)


## 船型一览：沿用同一张战场图，25 艘船（船型 0–24）全放在规则视窗里的海面上，同一朝向（右上）。
func _fleet_sheet(session: GameSession, source: BattleState) -> BattleState:
	var state: GameState = session.ctx.state
	var battle: BattleState = BattleState.new()
	battle.map = source.map
	battle.wind_direction = source.wind_direction
	battle.wind_strength = source.wind_strength
	battle.round_seq = source.round_seq
	battle.round_number = source.round_number
	battle.viewport = Rect2i(Vector2i(16, 21), Vector2i(13, 12))
	var side: BattleSide = battle.sides[0]
	side.is_player = true
	side.fleet_uid = state.player_fleet().uid
	side.world_position = _world
	for type_id: int in 25:
		var cell: Vector2i = (
			battle.viewport.position
			+ Vector2i(
				1 + (type_id % 5) * 2 + (1 if (type_id / 5) % 2 == 1 else 0), 1 + (type_id / 5) * 2
			)
		)
		if not battle.map.available(cell):
			cell = _nearest_water(battle.map, cell)
		var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
		ship.uid = state.alloc_uid()
		ship.type_id = type_id
		state.ships.append(ship)
		var unit: BattleUnit = BattleUnit.new()
		unit.side = 0
		unit.ship_uid = ship.uid
		unit.ordinal = type_id
		unit.position = cell
		unit.direction = 1
		unit.max_durability = 100
		unit.durability = 100
		side.units.append(unit)
	return battle


## 近岸海战：地形用 core 的采样器取世界位置周围 6×6，展开时另用独立随机流（不进游戏状态）。
func _battle(session: GameSession, data: GameData) -> BattleState:
	var state: GameState = session.ctx.state
	var battle: BattleState = BattleState.new()
	# 数据目录正被重建时世界地图缺失，战场会退成整片无岸的海（11-16 下令帧 r3 误拍）：报错退出，不出图。
	if data.world_map() == null:
		push_error("NK2_HD2D_SHOT 数据不完整（缺世界地图），可能正在重建")
		ToolQuit.quit(self, 2)
	_world = _coastal(data, _world, _land_side)
	var samples: PackedByteArray = BattleTerrainSampler.sample(data.world_map(), _world, _world)
	battle.map = (
		BattleMap.from_samples(samples, GameRng.create_main(7))
		if samples.size() == 36
		else BattleMap.new()
	)
	battle.wind_direction = 1
	battle.wind_strength = 3
	battle.round_seq = 3
	battle.round_number = 3
	var player: Fleet = state.player_fleet()
	var layouts: Array = [
		[
			[Vector2i(34, 27), 0, 15, 90],
			[Vector2i(31, 26), 1, 9, 60],
			[Vector2i(36, 28), 5, 20, 100]
		],
		[
			[Vector2i(33, 22), 3, 14, 30],
			[Vector2i(29, 23), 2, 10, 80],
			[Vector2i(36, 24), 4, 21, 15]
		]
	]
	if _attack_base:
		# 选目标底图：紧贴旗舰 1 艘、射程内 2 艘、射程外 1 艘（旗舰在 34,27，射程 4）。
		layouts[1] = [
			[Vector2i(35, 26), 3, 14, 70],
			[Vector2i(32, 24), 2, 10, 80],
			[Vector2i(37, 25), 4, 21, 60],
			[Vector2i(28, 20), 2, 15, 90]
		]
	for index: int in 2:
		var side: BattleSide = battle.sides[index]
		side.is_player = index == 0
		side.fleet_uid = player.uid if index == 0 else -1
		side.world_position = _world
		var ordinal: int = 0
		for spot: Array in layouts[index]:
			var cell: Vector2i = spot[0]
			if not battle.map.available(cell):
				cell = _nearest_water(battle.map, cell)
			var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
			ship.uid = state.alloc_uid()
			ship.type_id = spot[2]
			state.ships.append(ship)
			var unit: BattleUnit = BattleUnit.new()
			unit.side = index
			unit.ship_uid = ship.uid
			unit.ordinal = ordinal
			unit.position = cell
			unit.direction = spot[1]
			unit.max_durability = 100
			unit.durability = spot[3]
			unit.crew = 60
			unit.cannons = 12
			unit.cannon_range = 4
			unit.ammunition = 10
			if _attack_base and index == 1:
				unit.captain_id = 20 + ordinal  # 目标卡头像与船长名（只为拍图）
			if not _a2.is_empty() and index == 0:
				# 撤退两帧：我方舰栏是正在撤退的船，要有舰长头像；水手不超过人员舱。
				unit.captain_id = state.player.hero_id
				unit.crew = (
					maxi(1, int(ship.crew_capacity * 0.75)) if ship.crew_capacity > 0 else 40
				)
			if _attack_base:
				# 选目标底图：我方旗舰由主角指挥，水手按各船人员舱给四分之三（不出“60/15”超员数）。
				unit.captain_id = (
					state.player.hero_id if index == 0 and ordinal == 0 else unit.captain_id
				)
				unit.crew = (
					maxi(1, int(ship.crew_capacity * 0.75)) if ship.crew_capacity > 0 else 40
				)
			side.units.append(unit)
			battle.map.tiles[cell.y * BattleMap.WIDTH + cell.x] |= 0x20 << index
			ordinal += 1
	if _allies:
		_add_allies(state, battle)
	battle.center_player()
	if _viewport_at.x >= 0:
		battle.viewport.position = _viewport_at
	return battle


## RC-270：第 3 边（index 2，与玩家同阵营）两艘援军，摆在我方船旁。
func _add_allies(state: GameState, battle: BattleState) -> void:
	var side: BattleSide = battle.sides[2]
	side.world_position = _world
	for spot: Array in [[Vector2i(32, 28), 0, 12], [Vector2i(37, 26), 1, 18]]:
		var cell: Vector2i = spot[0]
		if not battle.map.available(cell):
			cell = _nearest_water(battle.map, cell)
		var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
		ship.uid = state.alloc_uid()
		ship.type_id = spot[2]
		state.ships.append(ship)
		var unit: BattleUnit = BattleUnit.new()
		unit.side = 2
		unit.ship_uid = ship.uid
		unit.ordinal = side.units.size()
		unit.position = cell
		unit.direction = spot[1]
		unit.max_durability = 100
		unit.durability = 80
		unit.crew = 60
		unit.cannons = 12
		unit.cannon_range = 4
		side.units.append(unit)
		battle.map.tiles[cell.y * BattleMap.WIDTH + cell.x] |= 0x20 << 2


## 起点附近找一处近岸点：6×6 采样里陆地占 25%–45%（看得到海岸与陆地材质）。找不到时用起点。
static func _coastal(data: GameData, start: Vector2i, side: String = "") -> Vector2i:
	var directed: bool = side in ["north", "south", "west"]
	for radius: int in range(0, 160 if directed else 40, 2):
		for dy: int in range(-radius, radius + 1, 2):
			for dx: int in range(-radius, radius + 1, 2):
				var cell: Vector2i = start + Vector2i(dx, dy)
				var samples: PackedByteArray = BattleTerrainSampler.sample(
					data.world_map(), cell, cell
				)
				if samples.size() != 36:
					continue
				var land: int = 0
				var near: int = 0
				var far: int = 0
				for index: int in samples.size():
					var is_land: int = 1 if samples[index] >= 0x34 else 0
					land += is_land
					# 6×6 样本按行排；near 为陆地那一半，far 为对面最远两排（列）。
					var row: int = floori(index / 6.0)
					var column: int = index % 6
					match side:
						"north":
							near += is_land if row < 3 else 0
							far += is_land if row >= 4 else 0
						"south":
							near += is_land if row >= 3 else 0
							far += is_land if row < 2 else 0
						"west":
							near += is_land if column < 3 else 0
							far += is_land if column >= 4 else 0
				if directed and (near < 16 or far > 0):
					continue
				if directed or (land >= 9 and land <= 16):
					print("NK2_HD2D_BATTLE world=%s land=%d" % [cell, land])
					return cell
	return start


static func _nearest_water(map: BattleMap, cell: Vector2i) -> Vector2i:
	for radius: int in range(1, 12):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var next: Vector2i = cell + Vector2i(dx, dy)
				if map.available(next):
					return next
	return cell


static func _has_sprite(parent: Node, texture: Texture2D) -> bool:
	for child: Node in parent.get_children():
		if child is Sprite3D and (child as Sprite3D).texture == texture:
			return true
	return false


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(label: String) -> void:
	for frame: int in 12:
		await process_frame
	var started: int = Time.get_ticks_usec()
	for frame: int in 30:
		await process_frame
	var frame_ms: float = (Time.get_ticks_usec() - started) / 30000.0
	# 缺数据等报错退出后脚本仍会往下走几帧：已在退出就不出图。
	if ToolQuit.quitting():
		return
	print("NK2_HD2D_BATTLE frame_ms=%.2f" % frame_ms)
	_render_info("before", label)
	await _capture(label)
	_render_info("after", label)


## 渲染统计（线 4 排查首次启动不画地形：区分资源没进显存与管线没编译完）。
static func _render_info(phase: String, label: String) -> void:
	var pipelines: int = 0
	for kind: RenderingServer.RenderingInfo in [
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
	]:
		pipelines += RenderingServer.get_rendering_info(kind)
	print(
		(
			"NK2_HD2D_RINFO %s %s primitives=%d draw_calls=%d video_mem_mib=%.1f pipelines=%d"
			% [
				label,
				phase,
				RenderingServer.get_rendering_info(
					RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
				),
				RenderingServer.get_rendering_info(
					RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
				),
				(
					RenderingServer.get_rendering_info(
						RenderingServer.RENDERING_INFO_VIDEO_MEM_USED
					)
					/ 1048576.0
				),
				pipelines,
			]
		)
	)


func _capture(label: String) -> void:
	await process_frame
	var image: Image = root.get_texture().get_image()
	var path: String = _output.path_join(label + ".png")
	image.save_png(path)
	var memory: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	print("NK2_HD2D_SHOT %s video_mem_mib=%.1f path=%s" % [label, memory / 1048576.0, path])


func _event(kind: StringName, data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func _peek_corner() -> void:
	if not _peek:
		return
	var screen: int = DisplayServer.get_primary_screen()
	var corner: Vector2i = (
		DisplayServer.screen_get_position(screen) + DisplayServer.screen_get_size(screen)
	)
	DisplayServer.window_set_position(corner - Vector2i(40, 40))
