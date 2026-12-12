# gdlint: disable=max-public-methods
# hd2d.md §11.4 V5：HD-2D 海战视图。画面在子视口里：BattleTerrain（复用 H3 海面与地表材质）、BattleGrid（格子贴花与
# 范围提示）、BattleUnitLayer（3D 船模、朝向、敌我识别环、旗舰标记）、BattleFxPlayer（炮击、接舷、沉没、冒烟着火）。
# 菜单与状态文字沿用共用的 CombatOverlay，右栏下半为舰船信息与战斗记录（Hd2dCombatPanels）。
# 只读 CombatService 查询；事件按捕获时的快照（BattleFrame）播放，演出期间不改状态、不消费随机。
# HD 皮肤下宿主经 attach_hud 挂上线 4 的 HdBattleHud（ui-hd2d.md §6.8）：旧的 CombatOverlay 面板、状态文字与右栏
# 隐藏，画面铺满整屏；视图把回合、风、双方船数、我方与敌方舰栏、战斗记录与指令菜单整份交给面板，
# 面板的指令仍走原来的 _selected。
class_name Hd2dBattleView
extends BattleViewBase
signal answered(command: BattleCommand)
signal picked(choice: Choice)

const DIRECTION_LABELS: Array[String] = ["↑", "↗", "↘", "↓", "↙", "↖"]
## 逐格移动每格的秒数（动画速度 1 时）。
const STEP_SECONDS: float = 0.2
## 截图、本地验证可覆盖海图区块目录（同 Hd2dSeaView.chunk_root）。
static var chunk_root: String = ""
## 截图夹具比较方案用：按段盖到 battle.json 上（merged_desc），游戏里为空。
static var desc_override: Dictionary = {}
var session: GameSession
var overlay: CombatOverlay
var panels: Hd2dCombatPanels
var board: Hd2dOverlayViewport
var units: Array[BattleUnit] = []
var cell_size: float = 1.0
var desc_reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
var resolver: ArtResolver
var projection: BattleHexProjection = BattleHexProjection.new()
var terrain: BattleTerrain
var grid: BattleGrid
var unit_layer: BattleUnitLayer
var fx: BattleFxPlayer
## 画面一角的风向标（COMBAT-7）：HD 面板下在我方舰栏上方，否则在画面右下角。
var wind_vane: BattleWindVane
## 视窗外敌舰的方位箭头（RC-227）。
var bearings: BattleBearingArrows
## HD 皮肤的海战面板；classic 皮肤或未挂时为 null，沿用 CombatOverlay。
var hud: HdBattleHud
## RC-412：drain 合并连续无动画事件的开关（测试对照旧路径用）与合并刷新次数。
var coalesce_quiet: bool = true
var quiet_flushes: int = 0
## RC-412：进点选的准备期间暂缓 HUD 推送的开关（测试对照旧路径用）与实际推送次数；暂缓中见 _hold_hud。
var hold_pick_pushes: bool = true
var hud_pushes: int = 0
## RC-446：面板实际更新次数（同一帧多次推送合成一次；hud_pushes 仍计推送请求）。
var hud_applies: int = 0
var _scene_desc: Dictionary = {}
var _hold_hud: bool = false
## RC-446：同一帧的 HUD 推送合并（BattleHudPush）。
var _hud_push: BattleHudPush = BattleHudPush.new(self)
## 接舷单挑期间放掉了地形、船模、特效与子视口渲染缓冲（hibernate）。
var _hibernating: bool = false
## 开战时解析器缓存的快照：休眠时把开战后载入的贴图、模型移出缓存（ArtResolver.evict_since）。
var _art_mark: Dictionary = {}
var _sea_ships: Dictionary = {}
var _terrain_classes: PackedByteArray = []
var _battle: BattleState
var _spec: BattleInputSpec
var _pick: MapPickSpec
var _queue: Array[BattleFrame] = []
var _sfx: BattleSfxCues = BattleSfxCues.new()
var _draining: bool = false
var _active: bool = true
var _cursor: Vector2i = Vector2i.ZERO
var _preview: Vector2i = Vector2i(-1, -1)
## 移动计划中已走的预览格（combat.move_preview 的 count 为步数）。
var _path: Array[Vector2i] = []
var _clicks: Hd2dBattleClickMove = Hd2dBattleClickMove.new()
var _targets: Hd2dBattleTargetPick = Hd2dBattleTargetPick.new()
var _retreat: Hd2dBattleRetreat = Hd2dBattleRetreat.new()
var _signals: Hd2dBattleSignals = Hd2dBattleSignals.new()
var _orders: Hd2dBattleOrders = Hd2dBattleOrders.new()
var _items: Hd2dBattleItems = Hd2dBattleItems.new()
var _detail: Hd2dBattleShipDetail = Hd2dBattleShipDetail.new()
var _selected_uid: int = -1
var _light_key: StringName = &""
var _weather_key: String = ""
## 面板当前的指令菜单（等输入时有值）、敌舰栏显示的船、最近一条战斗记录。
var _hud_menu: CombatHudMenu
var _enemy_uid: int = -1
## 画面当前的视窗与视窗外敌舰（平时取 core，演出时取快照）。
var _shown_view: Rect2i = Rect2i()
var _offscreen: Array[Vector2i] = []
var _last_log: String = ""


func configure(owner: GameSession, art: ArtResolver, speed: float = 1.0) -> void:
	session = owner
	resolver = art
	_art_mark = art.cache_mark() if art != null else {}
	animation_speed = maxf(0.0, speed)
	_active = true
	_terrain_classes = BattleFrame.capture_terrain(session.ctx.services.combat as CombatService)
	if board != null:
		board.stage.art = resolver
		board.stage.set_tier(Hd2dStage.preferred_tier)
		_build_scene()
	if not hold_refresh:
		refresh()


func _ready() -> void:
	overlay = CombatOverlay.new()
	add_child(overlay)
	overlay.selected.connect(_selected)
	panels = Hd2dCombatPanels.new(overlay)
	board = Hd2dOverlayViewport.new()
	board.name = "Board"
	overlay.root.add_child(board)
	overlay.root.move_child(board, 1)
	wind_vane = BattleWindVane.new()
	overlay.root.add_child(wind_vane)
	overlay.root.move_child(wind_vane, 2)
	bearings = BattleBearingArrows.new()
	overlay.root.add_child(bearings)
	overlay.root.move_child(bearings, 3)
	_scene_desc = merged_desc(desc_reader.scene(&"battle"), desc_override)
	_sea_ships = Hd2dSceneDesc.section(desc_reader.scene(&"sea"), "ships")
	board.stage.configure(_scene_desc)
	cell_size = maxf(0.25, Hd2dSceneDesc.number(_scene_desc, "cell_meters", cell_size))
	projection = BattleHexProjection.new(cell_size)
	board.stage.art = resolver
	_apply_light()
	terrain = BattleTerrain.new()
	terrain.name = "Terrain"
	board.stage.world.add_child(terrain)
	grid = BattleGrid.new()
	board.stage.world.add_child(grid)
	unit_layer = BattleUnitLayer.new()
	unit_layer.name = "Units"
	board.stage.world.add_child(unit_layer)
	fx = BattleFxPlayer.new()
	fx.name = "Fx"
	board.stage.world.add_child(fx)
	get_viewport().size_changed.connect(refresh)
	panels.layout()
	_build_scene()
	refresh()


func enter(_state: GameState) -> void:
	_active = true
	if not (hold_refresh and hud != null):  # attach_hud 刚刷过就不再刷
		refresh()
	hold_refresh = false


## 战场一次搭好：地形、格子贴花、船只层与特效。configure 与 _ready 谁后到谁搭（未 configure 不空搭，免误记占位）。
func _build_scene() -> void:
	if terrain == null or session == null:
		return
	var ships: Dictionary = _ship_scale()
	grid.configure(cell_size, resolver)
	wind_vane.configure(resolver)
	grid.shader_material.set_shader_parameter(
		"line_alpha",
		Hd2dSceneDesc.number(Hd2dSceneDesc.section(_scene_desc, "grid"), "line_alpha", 0.14)
	)
	unit_layer.configure(projection, terrain, resolver, ships)
	fx.configure(projection, unit_layer, terrain, resolver, _scene_desc)
	terrain.set_tier(board.stage.tier)
	terrain.configure_water(Hd2dSceneDesc.section(_scene_desc, "water"))
	terrain.town_desc = Hd2dSceneDesc.section(_scene_desc, "town")
	var here: Vector2i = BattleSite.world_cell(session)
	terrain.town_region = BattleSite.town_region(session, desc_reader)
	terrain.art = resolver
	terrain.land_desc = Hd2dSceneDesc.section(_scene_desc, "land")
	terrain.trees_desc = Hd2dSceneDesc.section(_scene_desc, "trees")
	terrain.town_focus = _viewport_area()
	terrain.build(_terrain_classes, cell_size, Hd2dSeaGround.chunk_root(chunk_root, resolver), here)


## 规则视窗在世界 xz 上的范围（城镇镇心取在附近）；没有战场时为空。
func _viewport_area() -> Rect2:
	if session == null or session.ctx == null:
		return Rect2()
	var battle: BattleState = (session.ctx.services.combat as CombatService).get_battle_state()
	if battle == null:
		return Rect2()
	var area: Rect2 = Rect2(projection.center_2d(battle.viewport.position), Vector2.ZERO)
	return area.expand(projection.center_2d(battle.viewport.end - Vector2i.ONE))


## 焦点朝陆地偏移（battle.json framing 的 land_bias_x/y_cells，格）：视窗仍一屏放全、推到另一侧，多露窗外陆地
## （效果图第 4 轮）。方向取全图陆地格相对视窗中心的平均方向；没有陆地或未配置时为零。
static func land_bias(classes: PackedByteArray, view: Rect2i, framing: Dictionary) -> Vector2:
	var bias: Vector2 = Vector2(
		Hd2dSceneDesc.number(framing, "land_bias_x_cells", 0.0),
		Hd2dSceneDesc.number(framing, "land_bias_y_cells", 0.0)
	)
	if bias == Vector2.ZERO or classes.size() != BattleMap.WIDTH * BattleMap.HEIGHT:
		return Vector2.ZERO
	var middle: Vector2 = Vector2(view.position) + Vector2(view.size) * 0.5
	var sum: Vector2 = Vector2.ZERO
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			if classes[y * BattleMap.WIDTH + x] == CombatService.TerrainClass.LAND:
				sum += (Vector2(x, y) + Vector2(0.5, 0.5) - middle).normalized()
	if sum.length() < 0.001:
		return Vector2.ZERO
	return sum.normalized() * bias


## 场景描述按段覆盖：override 里的字典段逐键盖到 base 的同名段上，其余键整段替换。
static func merged_desc(base: Dictionary, override: Dictionary) -> Dictionary:
	if override.is_empty():
		return base
	var result: Dictionary = base.duplicate(true)
	for key: Variant in override:
		var value: Variant = override[key]
		var current: Variant = result.get(key)
		if value is Dictionary and current is Dictionary:
			var section: Dictionary = current
			var patch: Dictionary = value
			section.merge(patch, true)
		else:
			result[key] = value
	return result


## 船长表：海上 sea.json 的 ships 段（船型设计船长、默认船型），按海战的米/单位换算并封顶（battle.json 的 ships 段）。
func _ship_scale() -> Dictionary:
	var battle_ships: Dictionary = Hd2dSceneDesc.section(_scene_desc, "ships")
	var result: Dictionary = battle_ships.duplicate()
	result["length_m"] = _sea_ships.get("length_m", [])
	result["default_type"] = _sea_ships.get("default_type", 0)
	result["meters_per_cell"] = Hd2dSceneDesc.number(battle_ships, "meters_per_unit", 15.333)
	result["max_cells"] = Hd2dSceneDesc.number(battle_ships, "max_units", 3.2)
	return result


func refresh() -> void:
	if session == null or session.ctx == null or board == null:
		return
	var started: int = FrameLog.begin()
	_refresh_now()
	FrameLog.lap(&"battle_refresh", started)


func _refresh_now() -> void:
	_apply_light()
	var combat: CombatService = session.ctx.services.combat
	var live: BattleState = combat.get_battle_state()
	if live != null:
		_battle = live
	if _battle == null:
		return
	# 演出排队时画面停在正在播放的快照上，不跳到 core 已领先的状态。
	if not _draining and _queue.is_empty():
		_show_units(combat.list_visible_units(), _battle, combat.list_offscreen_enemy_cells())
	_apply_weather(_battle)
	_layout_board()
	_show_wind(_battle)
	var values: Array = [
		DIRECTION_LABELS[posmod(_battle.wind_direction, DIRECTION_LABELS.size())],
		_battle.wind_strength,
		_battle.shown_round()
	]
	overlay.status.text = overlay.label(TextRef.ui("battle.status", values))
	if hud != null:
		_push_hud()
		_show_bearings()
		return
	panels.layout()
	panels.set_info(_ship_info())
	_show_bearings()


## 风向标：HD 面板下贴在我方舰栏上方，否则在画面右下角；指针按规则风向经镜头投到画面的方向。
func _show_wind(battle: BattleState) -> void:
	var k: float = UiScale.factor / 1.5
	if hud != null and is_instance_valid(hud) and hud.own_panel != null:
		wind_vane.place_above(hud.own_panel.get_global_rect(), k)
	else:
		wind_vane.place_in_corner(Rect2(board.position, board.size), k)
	var center: Vector3 = projection.center(battle.viewport.get_center())
	wind_vane.show_wind(battle.wind_direction, battle.wind_strength, board.stage.camera(), center)


## 方位箭头：方向按镜头把格投到屏幕后取；画面区域内贴边，避开面板和风向标。
func _show_bearings() -> void:
	if _hibernating or _offscreen.is_empty():
		bearings.clear()
		return
	var targets: Array[Vector2] = []
	for cell: Vector2i in _offscreen:
		targets.append(cell_screen_position(cell))
	var keepouts: Array[Rect2] = [wind_vane.get_global_rect()]
	if hud != null and is_instance_valid(hud):
		keepouts.append_array(hud.arrow_keepouts())
	var anchor: Vector2 = cell_screen_position(_shown_view.get_center())
	bearings.show_targets(anchor, targets, board.get_global_rect(), keepouts, UiScale.factor / 1.5)


## 画面区域：HD 面板下铺满整屏（顶栏、指令、舰栏都叠在画面上）；否则在命令侧栏左边、状态文字下方。
func _layout_board() -> void:
	if hud != null:
		board.position = Vector2.ZERO
		board.size = get_viewport().get_visible_rect().size
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	board.position = safe.position + Vector2(UiScale.px(8), UiScale.px(112))
	board.size = Vector2(
		maxf(1, overlay.panel.position.x - board.position.x - UiScale.px(8)),
		maxf(1, safe.end.y - board.position.y - UiScale.px(8))
	)


## 右栏舰船信息：正在下令的船在前（▶），其后为己方其余船只；数值与 classic 状态行相同。
func _ship_info() -> String:
	var lines: Array[String] = []
	var combat: CombatService = session.ctx.services.combat
	var selected: BattleUnit = combat.get_battle_unit(_selected_uid) if _selected_uid >= 0 else null
	if selected != null:
		lines.append("▶ " + _unit_line(selected))
	if _battle != null:
		for side: BattleSide in _battle.sides:
			if not side.is_player:
				continue
			for unit: BattleUnit in side.units:
				if unit != selected and unit.durability > 0:
					lines.append(_unit_line(unit))
	return "\n".join(lines)


func _unit_line(unit: BattleUnit) -> String:
	return overlay.label(
		TextRef.ui(
			"battle.unit_status",
			[_ship_name(unit.ship_uid), unit.durability, unit.crew, unit.ammunition]
		)
	)


## 只画 core 判定可见的单位（§4）；镜头对准 core 的逻辑视窗中心。
func _show_units(
	visible: Array[BattleUnit], battle: BattleState, offscreen: Array[Vector2i]
) -> void:
	units = visible
	_offscreen = offscreen
	_shown_view = battle.viewport
	unit_layer.animation_speed = animation_speed
	fx.animation_speed = animation_speed
	unit_layer.show_units(units, _looks(visible, battle))
	fx.update_damage()
	var view: Rect2i = battle.viewport
	grid.set_view(view)
	var middle: Vector2 = Vector2(view.position) + Vector2(view.size) * 0.5
	# 焦点相对视窗中心的偏移（battle.json framing）：让视窗落在效果图位置，避开底部舰栏。
	var framing: Dictionary = Hd2dSceneDesc.section(_scene_desc, "framing")
	middle += Vector2(
		Hd2dSceneDesc.number(framing, "focus_x_cells", 0.0),
		Hd2dSceneDesc.number(framing, "focus_y_cells", 0.0)
	)
	middle += land_bias(_terrain_classes, view, framing)
	board.stage.focus_on(Vector3(middle.x, 0.0, middle.y + 0.25) * cell_size)


## 每艘船的外观：船型（Ship.type_id）、旗色（玩家旗舰色；其余按 WorldService.fleet_look 的国别，查询不可用时
## 用 NPC 色）、敌我（所属一方是否玩家）。只读状态。
func _looks(visible: Array[BattleUnit], battle: BattleState) -> Dictionary:
	var result: Dictionary = {}
	var player_flag: Color = Hd2dSceneDesc.color(_sea_ships, "player_flag", Color("c8312c"))
	var npc_flag: Color = Hd2dSceneDesc.color(_sea_ships, "npc_flag", Color("e8e4dc"))
	var world: WorldService = session.ctx.services.world if session != null else null
	var combat: CombatService = session.ctx.services.combat
	var live: BattleState = combat.get_battle_state()
	var sides: Array[BattleSide] = live.sides if live != null else battle.sides
	for unit: BattleUnit in visible:
		var side: BattleSide = (
			sides[unit.side] if unit.side >= 0 and unit.side < sides.size() else null
		)
		# RC-270：友军援军与玩家同阵营（side.index % 2），底圈另用友军色（ally 且非 own）；旗色取它自己的舰队。
		var own: bool = side != null and side.is_player
		var ally: bool = side != null and combat.is_player_camp(side)
		var ship: Ship = session.ctx.state.ship(unit.ship_uid)
		var flag: Color = player_flag if own else npc_flag
		if not own and side != null and world != null and world.has_method(&"fleet_look"):
			var look: Dictionary = world.call(&"fleet_look", side.fleet_uid)
			flag = Hd2dSeaShip.flag_for(_sea_ships, look, npc_flag)
		result[unit.id()] = {
			"type": ship.type_id if ship != null else -1, "flag": flag, "ally": ally, "own": own
		}
	return result


## 天气与风：海面浪向随规则风向，暴风、无风、雾按 WorldService.sea_weather()（只读）。
func _apply_weather(battle: BattleState) -> void:
	var kind: StringName = &"clear"
	if session.ctx.services.world != null:
		kind = (session.ctx.services.world as WorldService).sea_weather()
	var key: String = "%s:%d:%d" % [kind, battle.wind_direction, battle.wind_strength]
	if key == _weather_key:
		return
	_weather_key = key
	terrain.set_weather(kind, battle.wind_direction, battle.wind_strength)


func _process(_delta: float) -> void:
	if terrain != null:
		grid.set_waves(terrain.wave_uniforms())


func request_input(spec: BattleInputSpec) -> BattleCommand:
	# 先记下正在下令的船：排队中的 combat.move_preview 要画在它身上。
	_selected_uid = spec.unit_uid
	await drain_events()
	var result: BattleCommand = BattleCommand.new()
	if not _active or session == null:
		result.cancelled = true
		return result
	var owner: FlowContext = session.ctx
	_spec = spec
	_selected_uid = spec.unit_uid
	refresh()
	_mark_input(spec)
	_clicks.resume.call_deferred(self, spec.id, _preview)
	if hud != null:
		_hud_menu = _input_menu(spec)
		_push_hud()
		if spec.id == &"combat.move":
			_clicks.show(self)
		result = await answered
		_retreat.note_command(result, spec.unit_uid, _hud_menu)
		_spec = null
		_hud_menu = null
		_push_hud()
		if session.ctx != owner:
			result.cancelled = true
		return result
	overlay.begin()
	if spec.id == &"combat.move":
		for direction: int in DIRECTION_LABELS.size():
			overlay.add_button(DIRECTION_LABELS[direction], &"step", direction)
		overlay.add_button(overlay.label(TextRef.ui("battle.undo")), &"undo", 0)
		overlay.add_button(overlay.label(TextRef.ui("battle.commit")), &"commit", 0)
	else:
		for index: int in spec.options.size():
			var option: MenuOption = spec.options[index]
			var action: StringName = (
				CommandRules.ACTIONS[index]
				if spec.id == &"combat.command" and index < CommandRules.ACTIONS.size()
				else &"turn"
			)
			var title: String = overlay.label(option.label)
			if spec.id == &"combat.turn":
				title = _clicks.turn_title(self, spec, option)
			overlay.add_button(title, action, option.value, option.enabled)
	overlay.add_button(overlay.label(TextRef.ui("common.cancel")), &"cancel", 0)
	overlay.focus_first()
	result = await answered
	_spec = null
	overlay.finish()
	if session.ctx != owner:
		result.cancelled = true
	return result


## 输入时的格子提示：光标落在正在下令的船上；移动时画范围和路径（Hd2dBattleClickMove）。
func _mark_input(spec: BattleInputSpec) -> void:
	grid.clear_marks()
	var combat: CombatService = session.ctx.services.combat
	var unit: BattleUnit = combat.get_battle_unit(spec.unit_uid)
	if spec.id != &"combat.move":
		_path.clear()
		_preview = Vector2i(-1, -1)
		unit_layer.clear_previews()
		_clicks.reset()
		grid.set_cursor(unit.position if unit != null else Vector2i(-1, -1))
		return
	_clicks.show(self)


## 移动的格子提示都从这里画：可达范围、预计路径、目的地。换画法只改这里。
func show_move_marks(
	area: Array[Vector2i], path: Array[Vector2i], goal: Vector2i, style: int
) -> void:
	grid.clear_marks()
	grid.set_cursor(goal)
	grid.set_cursor_style(style)
	grid.set_path(path)
	grid.set_range(area, BattleGrid.RANGE_MOVE)
	grid.set_route(_clicks.route(path))


## 移动计划当前的出发格：走过就是预览格，还没走时是船的规则格。
func move_here() -> Vector2i:
	if _preview.x >= 0 or session == null or _spec == null:
		return _preview
	var unit: BattleUnit = (session.ctx.services.combat as CombatService).get_battle_unit(
		_spec.unit_uid
	)
	return unit.position if unit != null else _preview


func move_moved() -> bool:
	return _preview.x >= 0


func move_path() -> Array[Vector2i]:
	return _path.duplicate()


func battle_state() -> BattleState:
	return _battle


## 面板发出指令前已自行停止接键，所以有面板时只看是否还有未答的输入请求。
func submit_command(action: StringName, value: int) -> bool:
	if _spec == null or overlay.paused or (hud == null and not overlay.waiting):
		return false
	var valid: bool = action == &"cancel"
	if _spec.id == &"combat.move":
		valid = (
			valid
			or action in [&"undo", &"commit"]
			or (action == &"step" and value >= 0 and value < DIRECTION_LABELS.size())
		)
	else:
		for index: int in _spec.options.size():
			var option: MenuOption = _spec.options[index]
			if not option.enabled:
				continue
			if _spec.id == &"combat.command":
				valid = (
					valid
					or (
						index < CommandRules.ACTIONS.size()
						and action == CommandRules.ACTIONS[index]
					)
				)
			else:
				valid = valid or (action == &"turn" and value == option.value)
	if not valid:
		return false
	var answer: BattleCommand = BattleCommand.new()
	answer.action = action
	answer.value = value
	answer.cancelled = action == &"cancel"
	overlay.waiting = false
	answered.emit(answer)
	return true


func pick_on_map(spec: MapPickSpec) -> Choice:
	if _orders.auto_target(spec) != null:
		return _orders.auto_target(spec)
	await drain_events()
	if not _active or session == null:
		return Choice.cancel()
	var owner: FlowContext = session.ctx
	_pick = spec
	overlay.map_navigation = true
	# RC-412：准备期间 refresh、_set_cursor 的 HUD 推送暂缓，末尾只建一次点选菜单、推一次（最终内容不变）。
	_hold_hud = hold_pick_pushes
	refresh()
	var combat: CombatService = session.ctx.services.combat
	var selected: BattleUnit = combat.get_battle_unit(_selected_uid)
	_set_cursor(
		(
			selected.position
			if selected != null and _battle.viewport.has_point(selected.position)
			else _battle.viewport.position
		)
	)
	var started: int = FrameLog.begin()
	_targets.begin(self, spec, selected)
	FrameLog.lap(&"battle_targets", started)
	_hold_hud = false
	if hud != null:
		_hud_menu = _pick_menu()
		_push_hud()
	else:
		overlay.begin()
		for direction: int in DIRECTION_LABELS.size():
			overlay.add_button(DIRECTION_LABELS[direction], &"cursor", direction)
		overlay.add_button(overlay.label(TextRef.ui("battle.commit")), &"pick", 0)
		overlay.add_button(overlay.label(TextRef.ui("common.cancel")), &"cancel", 0)
		overlay.focus_first()
	var answer: Choice = await picked
	_orders.note_pick(spec, answer)
	_detail.note_pick(spec, answer)
	_pick = null
	overlay.map_navigation = false
	_targets.end(self)
	grid.set_cursor(Vector2i(-1, -1))
	_hud_menu = null
	_push_hud()
	overlay.finish()
	return await _retreat.after_pick(self, spec, answer, owner)


## A2 帧 06、08、09、16、17：信号、下令、道具、敌船详情、舰队名单改用面板；别的交通用菜单。
func choose_here(menu: MenuSpec) -> Choice:
	if menu.id == &"combat.orders":
		return await _orders.choose(self, menu)
	if menu.id in [&"item.pick", &"item.action"]:
		return await _items.choose(self, menu)
	if menu.id in [&"combat.information.enemy_ship_panel", &"combat.information.fleets"]:
		return await _detail.choose(self, menu)
	return await _signals.choose(self, menu)


## A2 帧 11：撤退问句改成船旁气泡（Hd2dBattleRetreat）；别的确认交通用确认框。
func confirm_here(question: TextRef) -> Choice:
	return await _retreat.ask(self, question)


func select_map_cell(cell: Vector2i) -> bool:
	if _pick == null or overlay.paused:
		return false
	for unit: BattleUnit in units:
		if unit.position != cell:
			continue
		for option: MenuOption in _pick.options:
			if option.enabled and option.value == unit.id():
				overlay.waiting = false
				picked.emit(Choice.answer(option.value))
				return true
	_targets.reject(self, cell)
	return false


func _set_cursor(cell: Vector2i) -> void:
	_cursor = cell
	grid.set_cursor(cell)
	# 选格时敌舰栏显示光标下的敌船。
	if _pick != null:
		for unit: BattleUnit in units:
			if unit.position == cell and not _is_ally(unit):
				_enemy_uid = unit.id()
		_targets.hover(self, cell)
		if not _hold_hud:
			_hud_menu = _pick_menu() if hud != null else _hud_menu
			_push_hud()


func _selected(action: StringName, value: int) -> void:
	var accepted: bool = true
	if _pick == null and hud != null and _spec != null and _spec.id == &"combat.move":
		accepted = _clicks.answer(self, action, value)
	elif _pick == null:
		accepted = submit_command(action, value)
	elif action == &"cancel":
		picked.emit(Choice.cancel())
	elif action == &"pick":
		accepted = select_map_cell(_cursor)
	elif action == &"grid":
		_set_cursor(BattleGridNavigation.next_cell(_cursor, value, _battle.viewport.position))
	elif action == &"cursor":
		var next: Vector2i = CombatGeometry.neighbor(_cursor, value)
		if _battle.viewport.has_point(next):
			_set_cursor(next)
	# 面板发出指令后停止接键，等下一次 show_state；没被接受（选格时光标不在可选的船上等）就重新开放，
	# 否则取消、Esc、右键与点格都不再有反应（RC-100）。
	if not accepted and hud != null and _hud_menu != null:
		_push_hud()


func pick_cell(screen_pos: Vector2) -> Vector2i:
	if board == null:
		return Vector2i(-1, -1)
	var local: Vector2 = board.to_viewport(screen_pos)
	if local.x < 0:
		return Vector2i(-1, -1)
	return projection.pick(
		board.stage.camera(), local, Rect2i(0, 0, BattleMap.WIDTH, BattleMap.HEIGHT)
	)


## 战斗格在屏幕上的位置（格中心落地点）；拾取往返与触屏测试用。
func cell_screen_position(cell: Vector2i) -> Vector2:
	var center: Vector3 = projection.center(cell)
	return board.to_screen(Hd2dPicker.screen_of(board.stage.camera(), center))


func focus_on(_cell: Vector2i) -> void:
	# 镜头只跟随 core 视窗，不能由界面平移它。
	refresh()


func play_step(_from: Vector2i, _to: Vector2i, _direction: int) -> void:
	refresh()


func on_event(event: GameEvent) -> void:
	if event.type == &"combat.duel_started":
		hibernate()
	elif event.type == &"combat.duel_ended":
		wake()
	if (
		String(event.type).begins_with("combat.")
		and not String(event.type).begins_with("combat.duel_")
	):
		_queue.append(
			BattleFrame.capture(
				session.ctx.services.combat as CombatService, event, _terrain_classes
			)
		)


## 宿主转来的 audio.sfx / audio.sfx_clear：接管则排进播放队列，返回 true（见 BattleSfxCues）。
func defer_sfx(event: GameEvent, sink: Callable) -> bool:
	return _active and not _hibernating and _sfx.take(event, _queue, animation_speed, sink)


func drain_events() -> void:
	await _retreat.drain(self)
	while _draining:
		await get_tree().process_frame
	_draining = true
	await Hd2dBattleDrain.run(self)
	_draining = false


## 一个事件的演出：先按快照摆好船，再由船只层与特效播放器播放。时长只受动画速度影响，速度 0 时立即完成。
func _play_event(frame: BattleFrame) -> void:
	var event: GameEvent = frame.event
	_sfx.before(event)
	refresh()
	if event.type == &"combat.ship_sunk":
		# 沉没的船在快照里已不可见，先开始下沉补间，同步单位时才不会被直接移除。
		await fx.play_sink(_int(event.data, "id"))
	elif event.type == &"combat.moved":
		unit_layer.hold(_int(event.data, "id"))
	if frame.battle != null:
		_show_units(frame.units, frame.battle, frame.offscreen_enemies)
		_show_bearings()
	if event.type == &"combat.move_preview":
		_clicks.on_preview(event.data)
		var point: Vector2i = event.data.get("point", Vector2i(-1, -1))
		var count: int = _int(event.data, "count")
		_path.resize(clampi(count, 0, 255))
		if count > 0:
			_path[count - 1] = point
		_preview = point if count > 0 else Vector2i(-1, -1)
		unit_layer.preview(_selected_uid, point, _int(event.data, "direction"))
	elif event.type == &"combat.moved":
		_preview = Vector2i(-1, -1)
		_path.clear()
		_clicks.reset()
		grid.clear_marks()
		grid.set_cursor(Vector2i(-1, -1))
		var positions: Array = event.data.get("positions", [])
		var seconds: float = STEP_SECONDS / animation_speed if animation_speed > 0.0 else 0.0
		await unit_layer.move_along(
			_int(event.data, "id"), positions, _int(event.data, "direction"), seconds
		)
	elif event.type == &"combat.shot":
		grid.clear_marks()
		_enemy_side_target(_int(event.data, "attacker"), _int(event.data, "target"))
		await _sfx.shot(
			fx, _int(event.data, "attacker"), _int(event.data, "target"), _int(event.data, "damage")
		)
	elif event.type == &"combat.boarded":
		grid.clear_marks()
		await _sfx.board(fx, _int(event.data, "attacker"), _int(event.data, "target"))
	elif event.type == &"combat.log" and event.data.get("text") is TextRef:
		var ref: TextRef = event.data["text"]
		_last_log = overlay.label(ref)
		panels.push_log(_last_log)


static func _int(data: Dictionary, key: String) -> int:
	var raw: Variant = data.get(key, -1)
	return raw if raw is int else -1


func is_menu_waiting() -> bool:
	flush_hud()
	if hud != null:
		return hud.is_waiting()
	return overlay != null and overlay.waiting


func set_input_paused(value: bool) -> void:
	overlay.paused = value
	if hud != null:
		hud.paused = value


func _unhandled_input(event: InputEvent) -> void:
	if overlay == null or overlay.paused or not is_menu_waiting():
		return
	var moving: bool = _spec != null and _spec.id == &"combat.move"
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	var at: Vector2i = pick_cell(motion.position) if motion != null else _cursor
	if event is InputEventMouseMotion and moving:
		_clicks.hover(self, at)
	elif event is InputEventMouseMotion and _pick != null and at.x >= 0 and at != _cursor:
		_set_cursor(at)  # A2 第 2 帧：选目标时鼠标悬停也移光标（敌舰栏、亮圈、弹道跟着走）。
	if event is InputEventMouseMotion:
		return
	var point: Vector2
	var pressed: bool = false
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		point = mouse.position
		pressed = mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed
	elif event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		point = touch.position
		pressed = touch.pressed
	if not pressed:
		return
	var cell: Vector2i = pick_cell(point)
	if _pick != null:
		if cell.x >= 0 and cell != _cursor:
			_set_cursor(cell)
		select_map_cell(cell)
	elif moving:
		_clicks.go(self, cell)


func leave() -> void:
	if overlay != null:
		overlay.paused = false
	_active = false
	_sfx.flush(_queue)
	_queue.clear()
	if _spec != null:
		submit_command(&"cancel", 0)
	if _pick != null:
		picked.emit(Choice.cancel())
	if overlay != null:
		overlay.finish()
	flush_hud()  # RC-446：离开前推的内容先交付，不在离开之后再落到面板上


func configure_presentation(labeler: Callable, theme: Theme, layer: int) -> void:
	overlay.labeler = labeler
	overlay.root.theme = theme
	overlay.layer = layer


## 接舷单挑期间海战被叠层盖住（线 6 10-25 实测仍占约 135 MiB）：放掉地形节点与贴图、船模与粒子贴图，子视口缩到
## 2×2，开战后载入的贴图与模型移出解析器缓存；单挑结束按原参数重建。只动画面；船只节点与格子贴花照留。
func hibernate() -> void:
	if _hibernating or board == null:
		return
	_hibernating = true
	_queue = _sfx.flush(_queue)
	if terrain != null:
		terrain.release()
	unit_layer.release_models()
	fx.release()
	if resolver != null:
		resolver.evict_since(_art_mark)
	board.stretch = false
	board.viewport.size = Vector2i(2, 2)


func wake() -> void:
	if not _hibernating or board == null:
		return
	_hibernating = false
	board.viewport.size = Vector2i(board.size.max(Vector2.ONE))
	board.stretch = true
	if terrain != null:
		terrain.rebuild()
	unit_layer.restore_models()
	fx.restore()
	refresh()


func is_hibernating() -> bool:
	return _hibernating


func hide_view() -> void:
	overlay.root.hide()


func refresh_layout() -> void:
	if hud != null:
		refresh()
		return
	panels.layout()
	for button: Button in overlay.buttons:
		UiScale.touch_minimum(button)
		UiScale.control_font(button, 18)
	refresh()


func _ship_name(uid: int) -> String:
	var ship: Ship = session.ctx.state.ship(uid)
	if ship == null:
		return "—"
	return (
		ship.custom_name
		if not ship.custom_name.is_empty()
		else overlay.label(TextRef.of(StringName(ship.name_text_id)))
	)


## 命令侧栏、信息栏与状态文字的屏幕区域。
func protected_ui_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	if hud != null and is_instance_valid(hud):
		result.append_array(hud.rects())
	elif is_instance_valid(overlay):
		result.append(overlay.panel.get_global_rect())
		result.append(overlay.status.get_global_rect())
		result.append_array(panels.rects())
	return result


## 海战在海上进行：光照预设与 LUT 沿用海上的选色（hd2d-city.md 第 4.7 节，雾与暴风也用于海战），
## 只读 WorldService 的 get_palette_selection() 与 is_storm()；拿不到世界服务时用昼。
func _apply_light() -> void:
	if board != null:
		_light_key = BattleLook.apply_light(
			board.stage, terrain, session, desc_reader, _scene_desc, _light_key
		)


## HD 皮肤：挂上海战面板（ui-hd2d.md §6.8），隐藏旧面板与右栏、铺满整屏，指令接到 _selected，立刻发一次状态。
func attach_hud(value: HdBattleHud) -> void:
	hud = value
	hud.command.connect(_selected)
	hud.flush_pending = flush_hud
	hud.paused = overlay.paused
	for control: Control in [overlay.panel, overlay.status, panels.status_box, panels.info]:
		control.hide()
	refresh()
	_push_hud()


## 整份发给面板。RC-412：进点选的准备期间（_hold_hud）不推，准备完只推一次。
## RC-446：当场算好内容、帧末交给面板（BattleHudPush），同一帧多次推送面板只更新一次。
func _push_hud(frame: BattleFrame = null) -> void:
	if hud == null or not is_instance_valid(hud) or session == null or session.ctx == null:
		return
	if _hold_hud:
		return
	var started: int = FrameLog.begin()
	hud_pushes += 1
	_hud_push.push(frame)
	FrameLog.lap(&"battle_push_hud", started)


## 本帧待交的 HUD 内容立即交给面板（面板处理输入前、测试同帧回读时调）。
func flush_hud() -> void:
	_hud_push.flush()


## 输入菜单：一项对应一个原来的 CombatOverlay 按钮，动作词表不变；取消放在最后。
func _input_menu(spec: BattleInputSpec) -> CombatHudMenu:
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = spec.id
	if spec.id == &"combat.move":
		_clicks.add_rows(self, menu)
		return menu
	for index: int in spec.options.size():
		var option: MenuOption = spec.options[index]
		var action: StringName = (
			CommandRules.ACTIONS[index]
			if spec.id == &"combat.command" and index < CommandRules.ACTIONS.size()
			else &"turn"
		)
		# 指令菜单用 HD 面板自己的八项名称（#453 确认稿：移动、炮击、情报……），不用原版菜单字。
		var title: String = (
			overlay.label(TextRef.ui("battle.hud.action." + String(action)))
			if action != &"turn"
			else overlay.label(option.label)
		)
		if spec.id == &"combat.turn":
			title = _clicks.turn_title(self, spec, option)
		menu.options.append(CombatHudOption.make(title, action, option.value, option.enabled))
	menu.cancellable = spec.id != &"combat.command"  # 根层八项、无上一层不可取消（RC-354）
	if menu.cancellable:
		menu.options.append(
			CombatHudOption.make(overlay.label(TextRef.ui("common.cancel")), &"cancel", 0)
		)
	return menu


## 选格菜单：方向键移光标（grid），确认选格（pick），可取消。
func _pick_menu() -> CombatHudMenu:
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = &"combat.pick"
	menu.grid = true
	# A2 第 1 帧：攻击选目标只留“取消”，确认靠点船或确认键（grid 菜单的 pick）。
	if not _targets.attacking:
		menu.options.append(CombatHudOption.make(_clicks.commit_title(self, _cursor), &"pick", 0))
	menu.options.append(
		CombatHudOption.make(overlay.label(TextRef.ui("common.cancel")), &"cancel", 0)
	)
	return menu


## 炮击后敌舰栏显示被打的敌船（我方挨打时显示开炮的敌船）。
## RC-363（RCW-0218）：按开炮方判断，见 Hd2dBattleTargetPick.enemy_side_uid。
func _enemy_side_target(attacker: int, target: int) -> void:
	_enemy_uid = Hd2dBattleTargetPick.enemy_side_uid(attacker, target, units, _is_ally)


func _is_ally(unit: BattleUnit) -> bool:
	return (session.ctx.services.combat as CombatService).is_player_camp_unit(unit)
