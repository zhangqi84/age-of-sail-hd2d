# A2 海战子层第 1～4 帧（用户 11-11 选 B，定稿 local/ui-spec/a2-battle/final/01～03）：攻击选目标的画面与点选。
# 射程画金线海图（淡染），可选目标脚下虚线金圈；悬停可选目标时亮圈、炮击画上抬的虚线弹道、相邻接舷换钩索标记
# 并把射程改淡红；点到不能打的格闪红叉、播拒绝短音、提示条写原因。
# 只是画面：可选目标仍是 core 给的 MapPickSpec 选项，射界、距离取 core 的纯函数只读判断。
class_name Hd2dBattleTargetPick
extends RefCounted

## 悬停目标的动作（BattleHudState.pick_action）。
const NONE: int = 0
const FIRE: int = 1
const BOARD: int = 2
## 红叉闪烁、原因停留的秒数。
const FLASH: float = 0.45
const REASON: float = 2.0

## 这次选格是不是攻击（只有攻击画射程、弹道与提示条）。
var attacking: bool = false
## 光标下可选目标的动作；NONE 表示光标不在可选目标上。
var action: int = NONE
## 提示条临时写的原因（点到不能打的格）；空串时写操作提示。
var reason: String = ""
var _from: BattleUnit
var _targets: Array[Vector2i] = []
var _hover: Vector2i = Vector2i(-1, -1)
var _token: int = 0


## 开始选格（原 _mark_pick）：可选的船标为目标；攻击另画射程。
func begin(view: Hd2dBattleView, spec: MapPickSpec, selected: BattleUnit) -> void:
	end(view)
	attacking = spec.id == &"combat.attack" and selected != null
	_from = selected
	if attacking:
		var reach: int = selected.cannon_range
		var cells: Array[Vector2i] = []
		for x: int in range(selected.position.x - reach, selected.position.x + reach + 1):
			for y: int in range(selected.position.y - reach, selected.position.y + reach + 1):
				var cell: Vector2i = Vector2i(x, y)
				var aimable: bool = cell != selected.position and CombatGeometry.inside(cell)
				if aimable and CombatGeometry.can_shoot(selected, cell):
					cells.append(cell)
		view.grid.set_range(cells, BattleGrid.RANGE_FIRE)
	for option: MenuOption in spec.options:
		if not option.enabled:
			continue
		for unit: BattleUnit in view.units:
			if unit.id() == option.value:
				_targets.append(unit.position)
	view.grid.set_targets(_targets)


func end(view: Hd2dBattleView) -> void:
	attacking = false
	action = NONE
	reason = ""
	_from = null
	_targets.clear()
	_hover = Vector2i(-1, -1)
	_token += 1
	view.grid.clear_marks()


## 光标（鼠标悬停或方向键）停到一格：可选目标亮圈，炮击画弹道，接舷改淡红并出钩索。
func hover(view: Hd2dBattleView, cell: Vector2i) -> void:
	if _hover in _targets:
		view.grid.set_targets([_hover], 1)
	_hover = cell
	action = NONE
	view.grid.set_route([])
	view.grid.set_board_tint(false)
	if not cell in _targets:
		return
	view.grid.set_targets([cell], 2)
	if not attacking:
		return
	if CombatGeometry.distance(_from.position, cell) == 1:
		action = BOARD
		view.grid.set_board_tint(true)
	else:
		action = FIRE
		view.grid.set_arc(_from.position, cell)


## 点到不能打的格：红叉闪一下、拒绝短音、提示条写原因（约 2 秒后回到操作提示）。
func reject(view: Hd2dBattleView, cell: Vector2i) -> void:
	if not attacking:
		return
	reason = view.overlay.label(TextRef.ui("battle.pick.reject." + reason_key(view, cell)))
	_token += 1
	var token: int = _token
	view.grid.set_cursor(cell)
	view.grid.set_cursor_style(BattleGrid.CURSOR_BLOCKED)
	if view.hud != null:
		view.hud.ui_sound.emit(&"reject")
	view.call(&"_push_hud")
	if not view.is_inside_tree():
		return
	# 计时挂在海战视图上（不用全局计时器）：画面先收起时一起停，不再把已释放的视图当参数交给回调。
	view.create_tween().tween_interval(FLASH).finished.connect(_unflash.bind(view, token))
	view.create_tween().tween_interval(REASON).finished.connect(_forget.bind(view, token))


## 不能打的原因：没船、我方的船、没炮弹、射程外、不在舷侧射界。
func reason_key(view: Hd2dBattleView, cell: Vector2i) -> String:
	var ship: BattleUnit = null
	for unit: BattleUnit in view.units:
		if unit.position == cell and unit.durability > 0:
			ship = unit
	if ship == null:
		return "empty"
	if (view.session.ctx.services.combat as CombatService).is_player_camp_unit(ship):
		return "own"
	if _from == null:
		return "range"
	if _from.ammunition == 0:
		return "ammo"
	if CombatGeometry.distance(_from.position, cell) > _from.cannon_range:
		return "range"
	return "arc"


## 悬停接舷时钩索标记的位置（两船中点，屏幕坐标）；不是接舷时为 (-1, -1)。
func hook_point(view: Hd2dBattleView) -> Vector2:
	if action != BOARD or _from == null:
		return Vector2(-1, -1)
	return (view.cell_screen_position(_from.position) + view.cell_screen_position(_hover)) * 0.5


## 把选目标的状态写进 HUD 状态：动作、提示条、钩索位置。
func fill(view: Hd2dBattleView, state: BattleHudState) -> void:
	if not attacking:
		return
	state.pick_attacking = true
	state.pick_action = action
	state.pick_reason = reason
	state.pick_hook = hook_point(view)


func _unflash(view: Hd2dBattleView, token: int) -> void:
	if token != _token or not is_instance_valid(view):
		return
	view.grid.set_cursor_style(BattleGrid.CURSOR_PLAIN)
	var back: Vector2i = view.get(&"_cursor")
	view.grid.set_cursor(back)


func _forget(view: Hd2dBattleView, token: int) -> void:
	if token != _token or not is_instance_valid(view):
		return
	reason = ""
	view.call(&"_push_hud")


## 选格菜单：方向键移光标（grid），确认选格（pick），可取消。
func menu_for(view: Hd2dBattleView) -> CombatHudMenu:
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = &"combat.pick"
	menu.grid = true
	# A2 第 1 帧：攻击选目标只留“取消”，确认靠点船或确认键（grid 菜单的 pick）。
	if not attacking:
		menu.options.append(
			CombatHudOption.make(view._clicks.commit_title(view, view._cursor), &"pick", 0)
		)
	menu.options.append(
		CombatHudOption.make(view.overlay.label(TextRef.ui("common.cancel")), &"cancel", 0)
	)
	return menu


## RC-363、RCW-0286：炮击、接舷都先查全战场的攻击方，不能从可见船只推断阵营。
## 攻击方是敌舰就只看它，否则检查被攻击方。敌舰已沉、撤退或不可见时不回退到我方。
static func enemy_side_uid(attacker: int, target: int, combat: CombatService) -> int:
	var source: BattleUnit = combat.get_battle_unit(attacker) if attacker >= 0 else null
	if source != null and not combat.is_player_camp_unit(source):
		return BattleHudFeed.enemy_uid(combat, attacker)
	return BattleHudFeed.enemy_uid(combat, target)
