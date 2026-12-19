# 验收：无（RC-416：海上鼠标点海面跨不过 720 格分段的接缝）
# 原版把世界按 x÷720 分三段，任意点航行的 23×23 选框（SeaViewRules）与 72 格寻路窗口（NpcRules）都夹在
# 当前段内；鼠标点到别的段的海面时先收到缝边、再点就落在船位上打红叉，纯鼠标过不去。航行规则不动：
# 点到别的段时改为朝点击方向一步一步走（与键盘按住那个方向同一条 MoveRules 路径，耗时、补给、遭遇照常），
# 进了新段、目标落进新选框后照常走任意点航行（原版 AutoPilotFlow.destination）。
# 走不动（前方与两侧都不可通行）时清掉并打红叉；跨段后走了 AFTER_CROSS 格仍进不了选框、或总计走满
# MAX_CELLS 格、或连续 STALL_TICKS 拍没挪格，就停下清掉，不沿缝一直蹭、不原地空转。
class_name Hd2dSeaSeamClick
extends RefCounted

const NONE: Vector2i = Vector2i(-1, -1)
## 跨段后最多再走几格等目标进新选框。
const AFTER_CROSS: int = 3
## 一次点击最多替玩家走几格（拉远缩放跨 720 格分段接缝时留足余量）。
const MAX_CELLS: int = 80
## 跨段后目标在新段内、离旗舰不超过该格距（格）时直接交还自动航行接管。
const HANDOFF_REACH: int = 60
## 连续多少拍船格不变就算卡住（最慢的船一格约十来拍）。
const STALL_TICKS: int = 60

## 远目标（世界格，x 已按地图宽取模）；没有时为 NONE。
var target: Vector2i = NONE
var _point: Vector2 = Vector2.ZERO
var _start_strip: int = -1
var _last: Vector2i = NONE
var _cells: int = 0
var _after: int = 0
var _still: int = 0
## 正在由 aim 自己交出第一步（视图的等待循环据此不把它当成玩家的新命令）。
var _emitting: bool = false


func active() -> bool:
	return target != NONE


func clear() -> void:
	target = NONE
	_last = NONE
	_cells = 0
	_after = 0
	_still = 0


## 直接点海面：点到别的段时记下远目标并交出第一步（返回 NONE，调用方不再走任意点航行）；
## 同段照旧返回 Hd2dSeaClick.screen_destination_cell 的结果。
func aim(view: Hd2dSeaView, point: Vector2, cell: Vector2i) -> Vector2i:
	clear()
	var map: WorldMapDef = _map(view)
	if cell == NONE or map == null:
		return Hd2dSeaClick.screen_destination_cell(view, point, cell)
	var wrapped: Vector2i = Vector2i(posmod(cell.x, map.width), cell.y)
	if strip(wrapped.x, map) == strip(view._position.x, map) or wrapped.y < 0:
		return Hd2dSeaClick.screen_destination_cell(view, point, cell)
	if arm(view, point, wrapped):
		var command: SeaCommand = next(view)
		if command != null:
			view.controls.waiting = false
			view.course_accepted.emit()
			_emitting = true
			view.controls.answered.emit(command.action, command.value)
			_emitting = false
	return NONE


## 仅挂起跨段远目标（不立即发航行命令）：供选点态退出 pick 后由 Hd2dSeaView.request_input 接管，
## 按最短环绕方向逐步过段，过段后再交还任意点航行与村落泊位折算。
func arm(view: Hd2dSeaView, point: Vector2, wrapped: Vector2i) -> bool:
	clear()
	var map: WorldMapDef = _map(view)
	if map == null or wrapped.y < 0 or wrapped.y >= map.height:
		return false
	var ship: Vector2i = view._position
	var heading: int = heading_to(ship, wrapped, map.width)
	if heading < 0 or not movable(map, ship, heading):
		if view.stage != null:
			Hd2dCityClick.mark_refused(view.stage, point)
		return false
	target = wrapped
	_point = point
	_start_strip = strip(ship.x, map)
	_last = ship
	return true


## 等待循环收到玩家的命令（不是本类交出的那一步）时清掉远目标：按键、停船、开菜单都算玩家接手。
func observe() -> void:
	if not _emitting:
		clear()


## 每次等输入时调（键盘没按着时）：远目标进了选框就交任意点航行，否则再交一步；没有远目标返回 null。
func next(view: Hd2dSeaView) -> SeaCommand:
	if not active():
		return null
	var map: WorldMapDef = _map(view)
	var ship: Vector2i = view._position
	if map == null:
		clear()
		return null
	if ship != _last:
		_cells += 1
		_still = 0
		if strip(ship.x, map) != _start_strip:
			_after += 1
	else:
		_still += 1
	_last = ship
	var box: Rect2i = Rect2i(view.origin, Vector2i(Hd2dSeaView.PICK_SPAN, Hd2dSeaView.PICK_SPAN))
	var result: SeaCommand = SeaCommand.new()
	var dx: int = posmod(target.x - ship.x + map.width / 2, map.width) - map.width / 2
	var in_reach: bool = (
		box.has_point(target) or maxi(absi(dx), absi(target.y - ship.y)) <= HANDOFF_REACH
	)
	if (
		strip(ship.x, map) == strip(target.x, map)
		and strip(ship.x, map) != _start_strip
		and in_reach
	):
		view._queued_pick = target
		clear()
		result.action = &"destination"
		return result
	if _after > AFTER_CROSS or _cells >= MAX_CELLS or _still >= STALL_TICKS:
		clear()
		return null
	var heading: int = heading_to(ship, target, map.width)
	if heading < 0 or not movable(map, ship, heading):
		clear()
		if view.stage != null:
			Hd2dCityClick.mark_refused(view.stage, _point)
		return null
	result.action = &"move"
	result.value = heading
	return result


func _map(view: Hd2dSeaView) -> WorldMapDef:
	if view.session == null or view.session.ctx == null:
		return null
	return view.session.ctx.data.world_map()


## 所在的 720 格段（原版 MOD05 分段）。
static func strip(x: int, map: WorldMapDef) -> int:
	return IntOps.div_trunc(posmod(x, map.width), MoveRules.PART_WIDTH)


## 从 ship 指向 goal 的八方向（MoveRules.VECTORS 的下标）；东西向按地图宽取最短绕法。到了返回 −1。
static func heading_to(ship: Vector2i, goal: Vector2i, width: int) -> int:
	var dx: int = posmod(goal.x - ship.x + width / 2, width) - width / 2
	var dy: int = goal.y - ship.y
	if dx == 0 and dy == 0:
		return -1
	var step: Vector2i = Vector2i(signi(dx), signi(dy))
	# 斜率小于一半时取正方向，免得几乎水平的点击一路斜走。
	if absi(dy) * 2 < absi(dx):
		step.y = 0
	elif absi(dx) * 2 < absi(dy):
		step.x = 0
	return MoveRules.VECTORS.find(step)


## 与 MoveRules.step 同样试 heading 与左右两偏：有一格 2×2 船体可通行就算走得动。跨段那一步照 MoveRules.attempt
## 多跳一格、保持原行（每段最右一列船停不住），再按地图宽取模。
static func movable(map: WorldMapDef, ship: Vector2i, heading: int) -> bool:
	for direction: int in [heading, (heading + 1) & 7, (heading - 1) & 7]:
		var delta: Vector2i = MoveRules.VECTORS[direction]
		var cell: Vector2i = ship + delta
		var part: int = IntOps.div_trunc(ship.x, MoveRules.PART_WIDTH)
		var local: int = cell.x - part * MoveRules.PART_WIDTH
		if local < 0 or local > MoveRules.PART_WIDTH - 2:
			cell = Vector2i(cell.x + signi(delta.x), ship.y)
		if MoveRules.passable(map, Vector2i(posmod(cell.x, map.width), cell.y)):
			return true
	return false
