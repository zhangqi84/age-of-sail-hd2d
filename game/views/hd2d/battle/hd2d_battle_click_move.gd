# 海战移动操作（用户 2026-11-05 定）：不要方向菜单，鼠标点目的地，键盘手柄光标选目的地，两者同一套流程：
# 悬停看可达范围和路径；第一次落定（船停到目的地），再点一次或“确定”出发，确认框保留；右键或“撤销”退回起点。
# 每一步仍是一次 combat.move 的 step 指令，由 core 裁定；范围和路径都取 core 的只读查询（MovePlan.reach）。
class_name Hd2dBattleClickMove
extends RefCounted

## plan 的返回值：确定这次移动。
const COMMIT: int = -2
## plan 的返回值：一步没走时点船所在格，进原地转向。
const TURN: int = -3

## 还能到的格 → 方向序列；不计转向力门槛的同一查询（判断到不了的原因）。
var reach: Dictionary = {}
var reach_free: Dictionary = {}
## 光标所在格（鼠标悬停或方向键移动）；x < 0 表示还没动过，取船所在格。
var target: Vector2i = Vector2i(-1, -1)
## 本次移动的起点：航线从这里画。
var start: Vector2i = Vector2i(-1, -1)
var _steps: Array[int] = []
var _expect: Vector2i = Vector2i(-1, -1)
var _undo: int = 0
var _leaving: bool = false


## 从 here 到 cell：返回第一步的方向（0–5），剩下的记着等下一次移动请求；到不了为 -1。
func plan(here: Vector2i, cell: Vector2i, moved: bool) -> int:
	_steps.clear()
	if cell == here:
		return COMMIT if moved else TURN
	var route: PackedByteArray = reach.get(cell, PackedByteArray())
	if route.is_empty():
		return -1
	for direction: int in route:
		_steps.append(direction)
	return _pop(here)


## combat.move_preview：core 每次等输入前重算一次范围。
func on_preview(data: Dictionary) -> void:
	reach = data.get("reach", {})
	reach_free = data.get("reach_free", {})
	if data.get("count", 1) == 0:
		start = data.get("point", start)


func reset() -> void:
	reach = {}
	reach_free = {}
	target = Vector2i(-1, -1)
	start = Vector2i(-1, -1)
	_steps.clear()
	_undo = 0


## 新的输入请求到来（视图在 request_input 里延迟调用）：接着走、接着撤，或从转向菜单退出。
func resume(view: Hd2dBattleView, spec_id: StringName, preview: Vector2i) -> void:
	var leaving: bool = _leaving
	_leaving = false
	if leaving and spec_id == &"combat.turn":
		view.submit_command(&"cancel", 0)
	elif spec_id != &"combat.move":
		_steps.clear()
		_undo = 0
	elif _undo > 0:
		_undo -= 1
		view.submit_command(&"undo", 0)
	elif not _steps.is_empty() and preview == _expect:
		view.submit_command(&"step", _pop(preview))
	else:
		_steps.clear()


## 面板和按键的作答；返回 false 表示没接受，视图重新开放面板。
func answer(view: Hd2dBattleView, action: StringName, value: int) -> bool:
	if action == &"grid":
		_move_cursor(view, value)
		return true
	if action == &"pick":
		return go(view, _cursor(view))
	if action == &"undo_all" or (action == &"cancel" and view.move_moved()):
		return _back(view)
	if action in [&"leave", &"cancel"]:
		return _leave(view)
	return view.submit_command(&"cancel" if action == &"turn_mode" else action, value)


func _move_cursor(view: Hd2dBattleView, key: int) -> void:
	var window: Rect2i = view.battle_state().viewport
	var from: Vector2i = _cursor(view)
	if not window.has_point(from):
		from = view.move_here()
	hover(view, BattleGridNavigation.next_cell(from, key, window.position))


func hover(view: Hd2dBattleView, cell: Vector2i) -> void:
	if cell != target:
		target = cell
		show(view)


## 点格或确认键：落定、出发或进原地转向；到不了时不动，光标留在原处看原因。
func go(view: Hd2dBattleView, cell: Vector2i) -> bool:
	hover(view, cell)
	var step: int = plan(view.move_here(), cell, view.move_moved())
	if step == COMMIT:
		return view.submit_command(&"commit", 0)
	if step == TURN:
		return view.submit_command(&"cancel", 0)
	return step >= 0 and view.submit_command(&"step", step)


## 按当前光标画范围、路径和目的地，写到不了的原因。
func show(view: Hd2dBattleView) -> void:
	var here: Vector2i = view.move_here()
	var cell: Vector2i = _cursor(view)
	var cells: Array[Vector2i] = []
	cells.assign(reach.keys())
	cells.append(here)
	var path: Array[Vector2i] = view.move_path()
	var at: Vector2i = here
	for direction: int in reach.get(cell, PackedByteArray()):
		at = CombatGeometry.neighbor(at, direction)
		path.append(at)
	var style: int = BattleGrid.CURSOR_PLAIN
	if cell != here or view.move_moved():
		var goal: bool = reach.has(cell) or cell == here
		style = BattleGrid.CURSOR_GOAL if goal else BattleGrid.CURSOR_BLOCKED
	view.show_move_marks(cells, path, cell, style)
	if view.hud != null:
		view.flush_hud()
		view.hud.show_hint(_reason(view, cell, here))


## 航线经过的格：起点加路径。
func route(path: Array[Vector2i]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [start]
	cells.append_array(path)
	return cells if start.x >= 0 else path


## 移动菜单：四行固定，方向键和确认键管光标，所以不抢焦点。
func add_rows(view: Hd2dBattleView, menu: CombatHudMenu) -> void:
	var moved: bool = view.move_moved()
	menu.grid = true
	menu.rows_idle = true
	menu.options.append(_row(view, "battle.commit", &"commit", moved))
	menu.options.append(_row(view, "battle.undo", &"undo_all", moved))
	menu.options.append(_row(view, "battle.hud.turn_in_place", &"turn_mode", not moved))
	menu.options.append(_row(view, "common.cancel", &"leave", true))


## 原地转向两项：原版共用提示 MESSAGE769，面板上两行一样分不清（RC-102），按相对船头标左转、右转加箭头。
func turn_title(view: Hd2dBattleView, spec: BattleInputSpec, option: MenuOption) -> String:
	var labels: Array[String] = Hd2dBattleView.DIRECTION_LABELS
	var unit: BattleUnit = (view.session.ctx.services.combat as CombatService).get_battle_unit(
		spec.unit_uid
	)
	var arrow: String = labels[posmod(option.value, labels.size())]
	if unit == null:
		return view.overlay.label(option.label) + " " + arrow
	var left: bool = option.value == posmod(unit.direction - 1, labels.size())
	var key: String = "battle.turn_left" if left else "battle.turn_right"
	return view.overlay.label(TextRef.ui(key, [arrow]))


## RC-263：攻击选格时光标停在相邻的敌船上，确认键写“接舷（可能决斗）”——距离 1 走接舷路径（先问决斗，
## 不决斗也有白刃伤亡），事先说明；其余情况仍写“确定”。规则不变（DEC-MODERNIZE 提示类改动）。
func commit_title(view: Hd2dBattleView, cell: Vector2i) -> String:
	var key: String = "battle.commit"
	var pick: MapPickSpec = view._pick
	var combat: CombatService = view.session.ctx.services.combat if view.session != null else null
	var selected: BattleUnit = (
		combat.get_battle_unit(view._selected_uid) if combat != null else null
	)
	if pick != null and pick.id == &"combat.attack" and selected != null:
		for unit: BattleUnit in view.units:
			if (
				unit.position == cell
				and not view._is_ally(unit)
				and CombatGeometry.distance(selected.position, cell) == 1
			):
				key = "battle.pick.board"
	return view.overlay.label(TextRef.ui(key))


func _row(view: Hd2dBattleView, key: String, action: StringName, on: bool) -> CombatHudOption:
	return CombatHudOption.make(view.overlay.label(TextRef.ui(key)), action, 0, on)


func _cursor(view: Hd2dBattleView) -> Vector2i:
	return target if target.x >= 0 else view.move_here()


func _reason(view: Hd2dBattleView, cell: Vector2i, here: Vector2i) -> String:
	var stuck: bool = not view.move_moved() and reach.is_empty()
	if stuck and cell == here:
		var facing: int = 0
		for unit: BattleUnit in view.units:
			if unit.id() == view._selected_uid:
				facing = unit.direction
		return view.overlay.label(stuck_hint(view.battle_state().map, here, facing))
	if cell.x < 0 or cell == here or reach.has(cell):
		return ""
	var key: String = "battle.move.no_budget"
	var map: BattleMap = view.battle_state().map
	if CombatGeometry.inside(cell) and map.tiles[AiScores.index(cell)] & 0x80:
		key = "battle.move.land_turn" if stuck else "battle.move.land"
		if CombatGeometry.edge(cell):
			key = "battle.move.edge_land"
	elif not map.available(cell):
		key = "battle.move.blocked"
	elif reach_free.has(cell):
		key = "battle.move.no_turn"
	return view.overlay.label(TextRef.ui(key))


func stuck_hint(map: BattleMap, here: Vector2i, facing: int) -> TextRef:
	if not reach_free.is_empty():
		return TextRef.ui("battle.move.turn_limited")
	for offset: int in [-1, 0, 1]:
		if map.available(CombatGeometry.neighbor(here, posmod(facing + offset, 6))):
			return TextRef.ui("battle.move.turn_budget")
	return TextRef.ui("battle.move.turn_blocked")


## 撤销退回起点：MovePlan.undo 保留原版的旧尾，退一部分再确定会多走，所以总是退到底。
func _back(view: Hd2dBattleView) -> bool:
	var count: int = view.move_path().size()
	if count == 0:
		return false
	_steps.clear()
	_undo = count - 1
	target = Vector2i(-1, -1)
	return view.submit_command(&"undo", 0)


## 放弃移动回指令菜单：core 取消后先到原地转向，那里再取消一次。
func _leave(view: Hd2dBattleView) -> bool:
	_steps.clear()
	_leaving = true
	return view.submit_command(&"cancel", 0)


func _pop(here: Vector2i) -> int:
	var direction: int = _steps.pop_front()
	_expect = CombatGeometry.neighbor(here, direction)
	return direction
