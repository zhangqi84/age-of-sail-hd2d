# RC-056（线 6 分派，Codex RCW-0013）：只用鼠标时海上点水面、点港名牌没反应。原版任意点航行只认视窗
# 23×23 格的选框（AutoPilotFlow.destination），HD-2D 海上镜头看得比选框大得多，点到选框外的海面或名牌
# 原来直接忽略、也没有提示。主导 2026-10-27 定：鼠标是用户批准的新增输入，点到选框外时按点击方向
# 开到选框边上（相当于键盘按住那个方向，不改航行规则），名牌同样；点不到格时打红叉。
class_name Hd2dSeaClick
extends RefCounted


## 从船格 ship 朝点击格 cell 走的直线上，落在选框 box 里的最后一格；船不在选框里时把 cell 夹进选框。
static func toward_box(ship: Vector2i, cell: Vector2i, box: Rect2i) -> Vector2i:
	if box.has_point(cell):
		return cell
	if not box.has_point(ship):
		return cell.clamp(box.position, box.end - Vector2i.ONE)
	var delta: Vector2i = cell - ship
	var steps: int = maxi(absi(delta.x), absi(delta.y))
	var last: Vector2i = ship
	for step: int in range(1, steps + 1):
		var t: float = float(step) / steps
		var point: Vector2i = Vector2i(roundi(ship.x + delta.x * t), roundi(ship.y + delta.y * t))
		if not box.has_point(point):
			break
		last = point
	return last


## 点海面选的任意点航行目标格：原版任意点只限视窗，点到选框外（海面或名牌）时按点击方向收到选框边上那一格；
## 点不到格、或点的不是船位却收到了船位上时打红叉，返回 (-1, -1)。
static func destination_cell(view: Hd2dSeaView, point: Vector2, cell: Vector2i) -> Vector2i:
	var box: Rect2i = Rect2i(view.origin, Vector2i(Hd2dSeaView.PICK_SPAN, Hd2dSeaView.PICK_SPAN))
	var aimed: Vector2i = cell
	if cell.x >= 0:
		cell = toward_box(view._position, cell, box)
	if (
		cell.x < 0
		or not box.has_point(cell)
		or (cell == view._position and aimed != view._position)
	):
		Hd2dCityClick.mark_refused(view.stage, point)
		return Vector2i(-1, -1)
	return cell


## RC-366（RCW-0215）：任意点航行的选格开着时（菜单“出航”，或自动航行到了非港口的目标后按原版重开选点）点海面，
## 按水面取格，和直接点海面同一套（名牌、选框边、红叉）。不按船体命中：船体投影框左右各半个船长、上到帆顶，
## 点在旗舰旁两三格的水面会被认成旗舰本身，选到旗舰所在格就“到达”又重开选点，只剩黄框、船不动、时间不走。
## 侦察、登陆等选格仍按船体命中（RC-118）。
static func pick_destination(view: Hd2dSeaView, point: Vector2, cell: Vector2i) -> void:
	cell = destination_cell(view, point, cell)
	if cell.x >= 0:
		view._select_pointer_cell(cell)


## 选格中松开鼠标或手指：任意点航行按水面取格（RC-366），其余选格按船体命中（RC-118）。
static func release_pick(view: Hd2dSeaView, point: Vector2) -> void:
	if view._pick.id == &"voyage.destination":
		var labels: Hd2dSeaPortLabels = view.port_labels
		var port: Vector2i = labels.hit_cell(point) if labels != null else Vector2i(-1, -1)
		pick_destination(view, point, port if port.x >= 0 else view.pick_cell(point))
		return
	view._select_pointer_cell(
		Hd2dSeaFleetPick.cell(view, point), Hd2dSeaFleetPick.fleet_at(view, point)
	)


## 海上视图当前的目的地格；没有时为 Hd2dSeaView.NO_DESTINATION。选点过程中不算（那时画光标）。
static func current_destination(view: Hd2dSeaView) -> Vector2i:
	if view._pick != null or view.controls == null:
		return Hd2dSeaView.NO_DESTINATION
	if not view.controls.path.is_empty():
		return view.controls.path[view.controls.path.size() - 1]
	var session: GameSession = view.session
	if session != null and session.ctx != null and session.ctx.state.voyage.auto_navigation:
		var fleet: Fleet = session.ctx.state.player_fleet()
		if fleet != null:
			return Vector2i(fleet.target_x, fleet.target_y)
	return Hd2dSeaView.NO_DESTINATION
