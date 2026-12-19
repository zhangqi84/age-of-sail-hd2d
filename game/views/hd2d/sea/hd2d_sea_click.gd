# RC-056（线 6 分派，Codex RCW-0013）：只用鼠标时海上点水面、点港名牌没反应。原版任意点航行只认视窗
# 23×23 格的选框（AutoPilotFlow.destination），HD-2D 海上镜头看得比选框大得多，点到选框外的海面或名牌
# 原来直接忽略、也没有提示。主导 2026-10-27 定：鼠标是用户批准的新增输入，点到选框外时按点击方向
# 开到选框边上（相当于键盘按住那个方向，不改航行规则），名牌同样；点不到格时打红叉。
class_name Hd2dSeaClick
extends RefCounted

const SEA_ACTIONS: Array[StringName] = [
	&"move",
	&"menu",
	&"info",
	&"organization",
	&"fleet",
	&"command",
	&"port_call",
	&"landing",
	&"destination",
	&"stop",
	&"chart",
	&"fleet_command",
	&"return_title"
]
const STOP_EVENTS: Array[StringName] = [
	&"world.sea_event",
	&"world.discovered",
	&"world.port_discovered",
	&"world.lookout_notice",
	&"combat.preparing",
	&"combat.started",
	&"voyage.arrived",
	&"voyage.landed"
]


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
	var map: WorldMapDef = (
		view.session.ctx.data.world_map()
		if view.session != null and view.session.ctx != null
		else null
	)
	if cell.y >= 0 and map != null and cell.y < map.height:
		var direct: Vector2i = Vector2i(posmod(cell.x, map.width), cell.y)
		if Hd2dSeaSeamClick.strip(direct.x, map) == Hd2dSeaSeamClick.strip(view._position.x, map):
			var box: Rect2i = Rect2i(
				view.origin, Vector2i(Hd2dSeaView.PICK_SPAN, Hd2dSeaView.PICK_SPAN)
			)
			if box.has_point(direct):
				view._select_pointer_cell(direct)
				return
			var answer: Choice = Choice.answer(0)
			answer.text = MapPickSpec.encode_world_cell(direct)
			view.picked.emit(answer)
			return
		# 跨 720 格分段或 2160 东西环绕缝：先挂起 seam 远目标再发出专用交接取消，
		# 核心层据此中止旧自动航行与村落意图并直接回 sea_input 取首个跨段步，避免继续执行旧航线到站。
		if view.seam != null and view.seam.arm(view, point, direct):
			var handoff: Choice = Choice.cancel()
			handoff.text = MapPickSpec.SEAM_HANDOFF
			view.picked.emit(handoff)
		return
	cell = destination_cell(view, point, cell)
	if cell.x >= 0:
		view._select_pointer_cell(cell)


## 点海面排好的格（NAV-18）：只给任意点航行的选点用，取一次即清；同段框外格经 WORLD_CELL 直交。
static func take_queued_pick(view: Hd2dSeaView, spec: MapPickSpec) -> Choice:
	var cell: Vector2i = view._queued_pick
	view._queued_pick = Vector2i(-1, -1)
	if cell.x < 0 or spec.id != &"voyage.destination":
		return null
	for option: MenuOption in spec.options:
		if not option.enabled or option.label == null or option.label.args.size() < 2:
			continue
		var x: int = option.label.args[0]
		var y: int = option.label.args[1]
		if cell == Vector2i(x, y):
			view._set_cursor(cell - view.origin)
			return Choice.answer(option.value)
	var direct: Choice = Choice.answer(0)
	direct.text = MapPickSpec.encode_world_cell(cell)
	return direct


## 选格中松开鼠标或手指：任意点航行按水面取格（RC-366），其余选格按船体命中（RC-118）。
static func release_pick(view: Hd2dSeaView, point: Vector2) -> void:
	if view._pick.id == &"voyage.destination":
		var labels: Hd2dSeaPortLabels = view.port_labels
		var port: Vector2i = labels.hit_cell(point) if labels != null else Vector2i(-1, -1)
		pick_destination(view, point, point_cell(view, point, port))
		return
	view._select_pointer_cell(
		Hd2dSeaFleetPick.cell(view, point), Hd2dSeaFleetPick.fleet_at(view, point)
	)


## 只在海面允许选格时处理拖动与松手。
static func handle_pick(view: Hd2dSeaView, event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mouse: InputEventMouseMotion = event
		if mouse.button_mask & MOUSE_BUTTON_MASK_LEFT:
			view._hover_pointer_cell(view.pick_cell(mouse.position))
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if GameInputActions.pressed(button, &"app_cancel"):
			view._map_cancel()
		elif button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			release_pick(view, button.position)
	elif event is InputEventScreenDrag:
		view._hover_pointer_cell(view.pick_cell((event as InputEventScreenDrag).position))
	elif event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if not touch.pressed:
			release_pick(view, touch.position)


## 画面点优先按港名牌、其次按可见村落屋群、最后按海面射线折算到世界格。
static func point_cell(view: Hd2dSeaView, point: Vector2, port: Vector2i) -> Vector2i:
	if port.x >= 0:
		return port
	var village: Dictionary = village_at(view, point)
	if not village.is_empty():
		var cell: Vector2i = village["cell"]
		if cell.x >= 0:
			return cell
	return view.pick_cell(point)


## 屏幕点命中的可见村落（按屏幕投影外接框加 pad，重叠取中心最近）；check_ui 为真时避开界面控件。
static func village_at(
	view: Hd2dSeaView, point: Vector2, pad: float = 4.0, check_ui: bool = false
) -> Dictionary:
	if view == null or view.stage == null or view.villages == null:
		return {}
	if check_ui:
		var viewport: Viewport = view.get_viewport()
		if viewport == null or not viewport.get_visible_rect().has_point(point):
			return {}
		var hovered_ui: Control = viewport.gui_get_hovered_control()
		if hovered_ui != null and hovered_ui.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return {}
	var camera: Camera3D = view.stage.camera()
	var best: Dictionary = {}
	var best_sq: float = INF
	for entry: Dictionary in view.villages.screen_entries(camera):
		var rect: Rect2 = entry["rect"]
		if not rect.grow(pad).has_point(point):
			continue
		var dist_sq: float = rect.get_center().distance_squared_to(point)
		if dist_sq < best_sq:
			best_sq = dist_sq
			best = entry
	return best


## 某可见村落当前在屏幕上的投影矩形；未挂载或不可见返回空矩形。
static func village_rect(view: Hd2dSeaView, site_id: int) -> Rect2:
	if view == null or view.stage == null or view.villages == null or site_id < 0:
		return Rect2()
	var viewport: Viewport = view.get_viewport()
	var center: Vector2 = (
		viewport.get_visible_rect().get_center() if viewport != null else Vector2.ZERO
	)
	var best: Rect2 = Rect2()
	var best_sq: float = INF
	for entry: Dictionary in view.villages.screen_entries(view.stage.camera()):
		if entry["id"] != site_id:
			continue
		var rect: Rect2 = entry["rect"]
		var dist_sq: float = rect.get_center().distance_squared_to(center)
		if dist_sq < best_sq:
			best_sq = dist_sq
			best = rect
	return best


## 村落旁“登陆”快捷钮挂点：默认村落右侧中点，右侧放不下时切左侧；不在屏内时 visible 为假。
static func village_anchor(view: Hd2dSeaView, site_id: int, button_width: float) -> Dictionary:
	var rect: Rect2 = village_rect(view, site_id)
	var viewport: Viewport = view.get_viewport() if view != null else null
	if viewport == null or not rect.has_area():
		return {"point": Vector2(-1, -1), "visible": false, "side": "right"}
	var screen: Rect2 = viewport.get_visible_rect()
	if not screen.intersects(rect):
		return {"point": Vector2(-1, -1), "visible": false, "side": "right"}
	if rect.end.x + button_width > screen.end.x:
		return {
			"point": Vector2(rect.position.x, rect.get_center().y), "visible": true, "side": "left"
		}
	return {"point": Vector2(rect.end.x, rect.get_center().y), "visible": true, "side": "right"}


## 当前镜头可视范围对应的世界格拾取包围盒（随缩放倍率动态扩展，x 不取模以兼容东西环绕拾取）。
static func pick_bounds(view: Hd2dSeaView) -> Rect2i:
	var reach: int = maxi(
		Hd2dSeaView.WINDOW / 2 + Hd2dSeaView.MARGIN, ceili(view._view_cells * 0.65) + 4
	)
	var center: Vector2i = (
		view._position if view._position.x >= 0 else view.origin + Vector2i(11, 11)
	)
	var top: int = center.y - reach
	var bottom: int = center.y + reach
	if view.session != null and view.session.ctx != null:
		var map: WorldMapDef = view.session.ctx.data.world_map()
		if map != null:
			top = maxi(0, top)
			bottom = mini(map.height - 1, bottom)
	return Rect2i(center.x - reach, top, reach * 2 + 1, maxi(1, bottom - top + 1))


## 直接点海面（同分段全屏直航）：接受画面内任意合法世界格，不再截断到 23×23 选框；
## 点不到格时打红叉返回 (-1, -1)。
static func screen_destination_cell(view: Hd2dSeaView, point: Vector2, cell: Vector2i) -> Vector2i:
	if cell.y < 0:
		Hd2dCityClick.mark_refused(view.stage, point)
		return Vector2i(-1, -1)
	var map: WorldMapDef = (
		view.session.ctx.data.world_map()
		if view.session != null and view.session.ctx != null
		else null
	)
	if map != null:
		if cell.y >= map.height:
			Hd2dCityClick.mark_refused(view.stage, point)
			return Vector2i(-1, -1)
		return Vector2i(posmod(cell.x, map.width), cell.y)
	if cell.x < 0:
		Hd2dCityClick.mark_refused(view.stage, point)
		return Vector2i(-1, -1)
	return cell


## 鼠标悬停在画面远处港口徽标、当前名牌或徽标与名牌之间的通道上时，返回该港口编号；离屏或未命中返回 -1。
static func hovered_port_id(view: Hd2dSeaView, mouse: Vector2) -> int:
	if view == null or view.stage == null or view._ports_data == null or view.session == null:
		return -1
	var viewport: Viewport = view.get_viewport()
	if viewport == null:
		return -1
	var screen: Rect2 = viewport.get_visible_rect()
	if not screen.has_point(mouse):
		return -1
	var hovered_ui: Control = viewport.gui_get_hovered_control()
	if hovered_ui != null and hovered_ui.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return -1
	var camera: Camera3D = view.stage.camera()
	var map: WorldMapDef = view._ports_data.world_map()
	var width: int = map.width if map != null else 0
	var max_dist: float = 36.0 * maxf(1.0, UiScale.factor / 1.5)
	var best: int = -1
	var best_sq: float = max_dist * max_dist
	var badges: Dictionary = {}
	for row: Dictionary in view._ports_data.table(&"ports"):
		var port: PortDef = PortDef.new(row)
		if port.world_x < 0 or port.world_y < 0:
			continue
		var dx: int = port.world_x - view._position.x
		if width > 0:
			var wrapped: int = posmod(dx, width)
			dx = wrapped - width if wrapped * 2 > width else wrapped
		var dy: int = port.world_y - view._position.y
		if maxi(absi(dx), absi(dy)) > ceili(view._view_cells * 0.65) + 4:
			continue
		var world: Vector3 = (
			Vector3(view._position.x + dx + 0.5, 0.4, port.world_y + 0.5) * view.cell_size
		)
		if camera.is_position_behind(world):
			continue
		var projected: Vector2 = camera.unproject_position(world)
		if not screen.has_point(projected):
			continue
		badges[port.id] = projected
		var dist_sq: float = projected.distance_squared_to(mouse)
		if dist_sq < best_sq:
			best_sq = dist_sq
			best = port.id
	if best >= 0 or view.port_labels == null:
		return best
	var shown: Array[int] = view.port_labels.shown_ids()
	var current: int = view.port_labels.hovered_port_id
	if (
		current >= 0
		and badges.has(current)
		and shown.has(current)
		and view.port_labels.plates.has(current)
	):
		var plate: Control = view.port_labels.plates[current]
		if plate.visible:
			var plate_rect: Rect2 = Rect2(plate.position, plate.size).grow(8.0)
			var badge_pos: Vector2 = badges[current]
			var badge_rect: Rect2 = Rect2(
				badge_pos - Vector2.ONE * max_dist, Vector2.ONE * (max_dist * 2.0)
			)
			if plate_rect.merge(badge_rect).has_point(mouse):
				return current
	for id: int in shown:
		if not badges.has(id) or not view.port_labels.plates.has(id):
			continue
		var shown_plate: Control = view.port_labels.plates[id]
		var hit_rect: Rect2 = Rect2(shown_plate.position, shown_plate.size).grow(4.0)
		if shown_plate.visible and hit_rect.has_point(mouse):
			return id
	return -1


## 海上视图当前的目的地格；没有时为 Hd2dSeaView.NO_DESTINATION。选点过程中不算（那时画光标）。
static func current_destination(view: Hd2dSeaView) -> Vector2i:
	if view._pick != null or view.controls == null:
		return Hd2dSeaView.NO_DESTINATION
	if view.seam != null and view.seam.active():
		var goal: Vector2i = view.seam.target
		var map: WorldMapDef = (
			view.session.ctx.data.world_map()
			if view.session != null and view.session.ctx != null
			else null
		)
		if map != null and map.width > 0:
			var dx: int = posmod(goal.x - view._position.x, map.width)
			if dx * 2 > map.width:
				dx -= map.width
			goal = Vector2i(view._position.x + dx, goal.y)
		return goal
	if not view.controls.path.is_empty():
		return view.controls.path[view.controls.path.size() - 1]
	var session: GameSession = view.session
	if session != null and session.ctx != null and session.ctx.state.voyage.auto_navigation:
		var fleet: Fleet = session.ctx.state.player_fleet()
		if fleet != null:
			return Vector2i(fleet.target_x, fleet.target_y)
	return Hd2dSeaView.NO_DESTINATION


## 海上指令列开合：开列清方向、转向目标、移动队列并立停自由手动弧；收列重设无输入计时，不追补开列时长。
static func on_menu_toggled(view: Hd2dSeaView, opened: bool) -> void:
	view._pace.pause_gap()
	if opened:
		var cut_arc: bool = (
			view._active
			and view._tween != null
			and view._tween.is_running()
			and view._pick == null
			and view.controls != null
			and Hd2dSeaArc.active(view)
		)
		view.stop_path(true)
		if cut_arc:
			view._pace.cut(view.player.position, view._tween_goal)
			view._cancel_animation()
	if not (
		view._active
		and view.controls != null
		and view.controls.is_waiting()
		and not view.controls.paused
	):
		return
	var auto: bool = (
		not opened
		and view.session != null
		and view.session.ctx != null
		and view.session.ctx.state.voyage.auto_navigation
	)
	view._arm_idle(maxf(0.0 if auto else view.idle_seconds(), Hd2dSeaView.PAUSED_RECHECK_SECONDS))


## 补间中途收到换向、点海面、下锚（TravelInput.interrupted）：截断这一步，船停在当前显示位置，request_input
## 当帧交出命令。按住同一航向不截断（照原版每 tick 取一次）；下锚中按方向起锚照样截断。
static func interrupt(action: StringName, value: int, view: Hd2dSeaView) -> void:
	if (
		not view._active
		or view._tween == null
		or not view._tween.is_running()
		or view._pick != null
	):
		return
	if view.controls.steering.enabled:
		if action == &"move" and view.controls.steering.redirect(view.controls.sea_goal(value)):
			return
		if action == &"destination":
			view.controls.release_held(true, true)
	var anchored: bool = view.session != null and view.session.ctx.state.voyage.anchored
	if action == &"move" and value == view._heading and not anchored:
		# 同向轻按也应接管自动导航，不能在抬键时丢失这次指令。
		if (
			not view.controls.steering.enabled
			or not (view.seam.active() or view.session.ctx.state.voyage.auto_navigation)
		):
			return
	view._pace.cut(view.player.position, view._tween_goal)
	view._cancel_animation()
