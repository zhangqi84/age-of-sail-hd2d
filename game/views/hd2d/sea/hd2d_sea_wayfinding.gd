# A2 海上整屏视图侧 7 样（线 4《A2-线4还原计划》第 3 节；接口 local/ui-spec/A2-线1海上视图侧接口.md）：
# 点船命中、目标船圈（N4）、目的地标记与航线虚线（N5、N6）、港名牌高亮与“靠港”钮挂点（N7）、侦察选格框（N10）、
# 登陆锚标与红叉（N11、N12）、海面标记与港名牌避开 GameHud.reserved_rects()。
# 缺省关（enabled），开着时海上视图挂本节点（attach）；自己每帧读视图状态，屏幕上的画在 CanvasLayer 第 8 层
# （Hd2dSeaWayfindingOverlay，低于 HUD 第 10 层）。只读视图与 core 的公有查询，不改规则。
class_name Hd2dSeaWayfinding
extends Node

signal landing_picked(cell: Vector2i)
## 点中一支他国舰队的船体（quick_pick 开着时）：界面据此出快捷环；这一下不再设目的地。
signal fleet_clicked(uid: int, point: Vector2)

const Water = preload("sea_route_water.gd")
const NO_CELL: Vector2i = Vector2i(-1, -1)
const OVERLAY_LAYER: int = 8
## 港名牌被 HUD 挡住时推开的间距（像素）。
const PLATE_GAP: float = 4.0
## 高亮名牌的放大倍数与提亮色（定稿帧 06：名牌整块亮起、比平时大一圈）。
const PLATE_LIT_SCALE: float = 1.25
const PLATE_LIT_TINT: Color = Color(1.25, 1.2, 1.1)
## 线 4 的“靠港”小钮设计尺寸（1920 宽）。
const DOCK_BUTTON: Vector2 = Vector2(120, 48)

## 总开关：A2 海上⑤起缺省开（线 1 2026-11-14 同意）；关着时海上视图不挂本节点，行为与原来完全一样。
static var enabled: bool = true

var view: Hd2dSeaView
var overlay: Hd2dSeaWayfindingOverlay
## 目标船圈：舰队 uid（-1 为无）与是否敌对（红圈）。
var target_uid: int = -1
var target_hostile: bool = false
## 侦察选格范围：窗口左上角格（NO_CELL 为不显示）与边长（格）；同规则 SeaScoutRules.cell(origin, 0..size²-1)。
var scout_origin: Vector2i = NO_CELL
var scout_size: int = 0
## 界面侧置位：只有等航行输入（没有对话、菜单、选格）时才拦点船，免得别的画面里也吃掉点击。
var quick_pick: bool = false
## 登陆点：格 → 可否登陆。
var landing: Dictionary[Vector2i, bool] = {}
## 界面指定要高亮的港（委任目的港列表当前行，定稿帧 06）；-1 为没有，按鼠标悬停。
var listed_port: int = -1
var _layer: CanvasLayer
var _hovered_port: int = -1
## 最近一次鼠标移动的位置（视口坐标）；悬停登陆格按它判断（窗口不在前台时系统光标位置不可靠）。
var _pointer: Vector2 = Vector2(-1.0e6, -1.0e6)


## 开关开着时给海上视图挂上本节点（海上视图 _ready 调用）。
static func attach(owner: Hd2dSeaView) -> void:
	if not enabled:
		return
	var node: Hd2dSeaWayfinding = Hd2dSeaWayfinding.new()
	node.name = "Wayfinding"
	node.view = owner
	owner.add_child(node)


## 海上视图上的本节点；开关关着时为 null（线 4 据此判断）。
static func of(owner: Node) -> Hd2dSeaWayfinding:
	return owner.get_node_or_null("Wayfinding") as Hd2dSeaWayfinding if owner != null else null


func _ready() -> void:
	LoadingPulse.beat()
	_layer = CanvasLayer.new()
	_layer.name = "WayfindingLayer"
	_layer.layer = OVERLAY_LAYER
	add_child(_layer)
	overlay = Hd2dSeaWayfindingOverlay.new()
	overlay.art = view.resolver if view != null else null
	_layer.add_child(overlay)


func _process(_delta: float) -> void:
	# RC-443：逐帧日志分段 sea_wayfinding（日志关着时不记）
	var started: int = FrameLog.begin()
	_process_body(_delta)
	FrameLog.lap(&"sea_wayfinding", started)


## 视图补间当帧挪动船位与镜头后立即同步叠层，避免 2D 航线和名牌落后 3D 镜头一帧。
static func sync_view_overlays(target_view: Hd2dSeaView) -> void:
	if target_view == null or target_view.stage == null:
		return
	if target_view.port_labels != null:
		target_view.port_labels.place(target_view.stage.camera())
	var way: Hd2dSeaWayfinding = of(target_view)
	if way != null:
		way.sync_now()


func sync_now() -> void:
	if overlay == null or not is_inside_tree():
		return
	_process_body(0.0)


func _process_body(_delta: float) -> void:
	if view == null or view.stage == null or view.get_viewport() == null:
		return
	overlay.size = view.get_viewport().get_visible_rect().size
	if overlay.art == null:
		overlay.art = view.resolver
	var reserved: Array[Rect2] = GameHud.reserved_rects()
	_avoid_plates(reserved)
	_hovered_port = port_at(view.get_viewport().get_mouse_position())
	# RC-397：本层（第 8 层）高于事件插图（SeaOverlay 第 0 层）、与剧情演出同层，盖着时整层收起。
	_layer.visible = not covered()
	if not _layer.visible:
		return
	_fill(reserved)
	overlay.queue_redraw()


## 有整屏画面盖着海图（SeaOverlay.COVER_GROUP：事件插图、剧情演出）。
func covered() -> bool:
	for cover: Node in get_tree().get_nodes_in_group(SeaOverlay.COVER_GROUP):
		if cover.has_method(&"covers_sea") and cover.call(&"covers_sea"):
			return true
	return false


## 1. 点船命中：屏幕点落在哪支画出来的舰队船体上（含旗舰），返回舰队 uid；没点中为 -1。
## 规则同 Hd2dSeaFleetPick（船体连帆的投影框，重叠取中心最近、旗舰打折），只认画出来的可见舰队。
func fleet_at(screen: Vector2) -> int:
	if view == null or view.stage == null or view.session == null:
		return -1
	var camera: Camera3D = view.stage.camera()
	var best: int = -1
	var nearest: float = INF
	var hero: Fleet = view.session.ctx.state.player_fleet()
	if hero != null and view.player != null and view.player.visible:
		var own: Rect2 = _hull(camera, view.player)
		if own.has_point(screen):
			nearest = screen.distance_to(own.get_center()) * Hd2dSeaFleetPick.FLAGSHIP_BIAS
			best = hero.uid
	if view.fleets == null:
		return best
	for uid: int in _drawn_uids():
		var ship: Hd2dSeaShip = view.fleets.ship_of(uid)
		var box: Rect2 = _hull(camera, ship)
		if box.has_point(screen) and screen.distance_to(box.get_center()) < nearest:
			nearest = screen.distance_to(box.get_center())
			best = uid
	return best


## 2. 目标船圈：给舰队 uid 显示（hostile 为红圈，否则金圈）；hide 收起。
func show_target_ring(uid: int, hostile: bool = false) -> void:
	target_uid = uid
	target_hostile = hostile


func hide_target_ring() -> void:
	target_uid = -1


## 4. 鼠标悬停中的港名牌（港号，没有为 -1）。
func hovered_port() -> int:
	return _hovered_port


## 4. “靠港”小钮挂点：港名牌右侧中点（side 为 right）；右侧放不下钮（DOCK_BUTTON 设计尺寸）时改给左侧中点
## （side 为 left，线 4 跟着翻钮的朝向）。名牌没显示时 visible 为假。
func dock_anchor(port_id: int) -> Dictionary:
	var plate: Control = _plate(port_id)
	if plate == null or not plate.visible or plate.modulate.a < 0.5:
		return {"point": Vector2(-1, -1), "visible": false, "side": "right"}
	var rect: Rect2 = Rect2(plate.position, plate.size)
	var width: float = view.get_viewport().get_visible_rect().size.x
	if rect.end.x + DOCK_BUTTON.x * Hd2dSeaWayfindingOverlay.scale_k() > width:
		return {
			"point": Vector2(rect.position.x, rect.get_center().y), "visible": true, "side": "left"
		}
	return {"point": Vector2(rect.end.x, rect.get_center().y), "visible": true, "side": "right"}


## 屏幕点落在哪块显示中的港名牌上（港号，没有为 -1）。
func port_at(point: Vector2) -> int:
	if view == null or view.port_labels == null:
		return -1
	for id: int in view.port_labels.shown_ids():
		var plate: Control = _plate(id)
		if plate != null and Rect2(plate.position, plate.size).grow(4.0).has_point(point):
			return id
	return -1


## 5. 侦察选格框：按规则实际能点的范围画——左上角格 origin、边长 size 格的方框，框外压暗。
func show_scout_window(origin: Vector2i, size: int) -> void:
	scout_origin = origin
	scout_size = size


func hide_scout_window() -> void:
	scout_origin = NO_CELL


## 6. 登陆点：cells 为 {格: 可否登陆}（由登陆流程算好），可登陆的画锚标、不可的画红叉；点到可登陆格发 landing_picked。
func show_landing(cells: Dictionary[Vector2i, bool]) -> void:
	landing = cells


func hide_landing() -> void:
	landing = {}


## 屏幕点落在哪个登陆格的标记上（标记半径内取格中心投影最近的）；没有为 NO_CELL。
func landing_at(point: Vector2) -> Vector2i:
	if view == null or view.stage == null:
		return NO_CELL
	var radius: float = (
		Hd2dSeaWayfindingOverlay.LANDING_SIZE * 0.5 * Hd2dSeaWayfindingOverlay.scale_k()
	)
	var best: Vector2i = NO_CELL
	var nearest: float = radius
	for cell: Vector2i in landing:
		var at: Dictionary = project(cell_center(cell))
		var spot: Vector2 = at["point"]
		if at["visible"] and point.distance_to(spot) <= nearest:
			nearest = point.distance_to(spot)
			best = cell
	return best


func _input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_pointer = motion.position


func _unhandled_input(event: InputEvent) -> void:
	if (
		view == null
		or not view._active
		or view.controls.paused
		or not event is InputEventMouseButton
	):
		return
	var button: InputEventMouseButton = event
	if button.button_index != MOUSE_BUTTON_LEFT:
		return
	if landing.is_empty():
		# 海上点击按下就生效（TravelInput._clicked），点船也在按下这一刻拦。
		if button.pressed:
			if button.shift_pressed and _steer_to_pointer(button.position):
				get_viewport().set_input_as_handled()
				return
			_quick_click(button.position)
		return
	if button.pressed:
		return
	var cell: Vector2i = landing_at(button.position)
	if cell == NO_CELL:
		return
	get_viewport().set_input_as_handled()
	if landing[cell]:
		landing_picked.emit(cell)
	else:
		# 点到不可登陆格：同城市、海上点不到格时的红叉（线 4 不处理）。
		Hd2dCityClick.mark_refused(view.stage, button.position)


## 屏幕方向反投到旗舰所在的海平面，不吸附整格或八个罗盘方向。
func _steer_to_pointer(point: Vector2) -> bool:
	if view == null or not view._active or view._pick != null or covered():
		return false
	if view.controls.paused or view.controls.movement_blocked or not view.controls.steering.enabled:
		return false
	var hit: Variant = Hd2dPicker.ground_point(view.stage.camera(), point, view.player.position.y)
	if hit is Vector3:
		var offset: Vector3 = hit - view.player.position
		var goal: Vector2 = Vector2(offset.x, offset.z)
		if goal.length_squared() > 0.0001:
			if view.controls.point_course(goal.normalized()):
				view.course_accepted.emit()
	return true


## 点船：命中他国舰队就交给界面（快捷环），并吃掉这一下，不再设目的地；点自己的船、空海面照旧。
func _quick_click(point: Vector2) -> void:
	if not quick_pick or view == null or view.session == null:
		return
	var uid: int = fleet_at(point)
	var hero: Fleet = view.session.ctx.state.player_fleet()
	if uid < 0 or (hero != null and uid == hero.uid):
		return
	get_viewport().set_input_as_handled()
	fleet_clicked.emit(uid, point)


## 侦察选格中屏幕点下的船：只认侦察框里的（含旗舰），框外或没在选格为 -1。
func scout_target(screen: Vector2) -> int:
	if scout_origin == NO_CELL or scout_size <= 0:
		return -1
	var uid: int = fleet_at(screen)
	var ship: Hd2dSeaShip = _ship(uid) if uid >= 0 else null
	if ship == null:
		return -1
	var cell: Vector2i = Vector2i(
		floori(ship.position.x / view.cell_size), floori(ship.position.z / view.cell_size)
	)
	return uid if Rect2i(scout_origin, Vector2i(scout_size, scout_size)).has_point(cell) else -1


## 世界格中心（米）。
func cell_center(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * view.cell_size, 0.0, (cell.y + 0.5) * view.cell_size)


## 世界点 → {"point": 屏幕点, "visible": 在镜头前}。
func project(world: Vector3) -> Dictionary:
	var camera: Camera3D = view.stage.camera()
	if camera.is_position_behind(world):
		return {"point": Vector2(-1, -1), "visible": false}
	return {"point": camera.unproject_position(world), "visible": true}


# UX-026：按四槽环的消费顺序投影，精确点航行不读取上次委任残留的节点。
func _route(marker: Node3D, reserved: Array[Rect2]) -> void:
	var ctx: FlowContext = view.session.ctx
	var map: WorldMapDef = ctx.data.world_map()
	var player: Vector3 = view.player.position
	var previous := Vector2(player.x, player.z) / view.cell_size - Vector2.ONE
	var target := Vector2(marker.position.x, marker.position.z) / view.cell_size - Vector2.ONE
	var cells: Array[Vector2] = []
	var complete: bool = true
	if ctx.state.voyage.auto_navigation:
		var fleet: Fleet = ctx.state.player_fleet()
		if fleet.waypoint_active:
			cells.append(Vector2(fleet.waypoint_x, fleet.waypoint_y))
		var graph: NpcGraph = ctx.data.npc_graph()
		if not fleet.exact_target and fleet.route_filled.has(true):
			complete = fleet.route_reaches_destination
			for offset: int in 4:
				var slot: int = (fleet.route_slot + offset) & 3
				if not fleet.route_filled[slot]:
					break
				var index: int = fleet.route_nodes[slot]
				if graph == null or index < 0 or index >= graph.nodes.size():
					complete = false
					break
				cells.append(Vector2(graph.position(index)))
	var width: int = map.width if map != null else 0
	var cursor: Vector2 = previous
	for i: int in cells.size():
		cells[i] = Water.nearest(cells[i], cursor, width)
		cursor = cells[i]
	target = Water.nearest(target, cursor, width)
	var goal: Dictionary = project(_route_world(target))
	var end: Vector2 = goal["point"]
	if goal["visible"] and not _covered(end, reserved):
		overlay.destination = end
	if complete:
		cells.append(target)
	var origin: Dictionary = project(_route_world(previous))
	if not origin["visible"]:
		return
	var start: Vector2 = origin["point"]
	var points := PackedVector2Array([start])
	for cell: Vector2 in cells:
		if cell.is_equal_approx(previous):
			continue
		if not Water.clear_segment(map, previous, cell):
			break
		var at: Dictionary = project(_route_world(cell))
		if not at["visible"]:
			break
		var point: Vector2 = at["point"]
		points.append(point)
		previous = cell
	overlay.route = points
	if points.size() == 2 and cells.size() == 1:
		var curve := Hd2dSeaWayfindingOverlay.route_curve(
			points[1], start, Hd2dSeaWayfindingOverlay.scale_k()
		)
		if Water.clear_curve(map, view.stage.camera(), view.cell_size, curve):
			overlay.safe_curve = curve


func _route_world(cell: Vector2) -> Vector3:
	return Vector3(cell.x + 1.0, 0.0, cell.y + 1.0) * view.cell_size


## 每帧填叠层：目标船圈、目的地与航线、悬停名牌高亮、侦察框、登陆点。落在 HUD 占用区里的标记不画。
func _fill(reserved: Array[Rect2]) -> void:
	var camera: Camera3D = view.stage.camera()
	_set_helm(camera, reserved)
	overlay.moored.clear()
	if view.fleets != null:
		for uid: int in view.fleets.drawn:
			var moored: Hd2dSeaShip = view.fleets.ship_of(uid)
			if moored == null or not moored.visible or not moored.get_meta(&"docked", false):
				continue
			if moored.opacity > 0.5 and not camera.is_position_behind(moored.position):
				var at: Vector2 = camera.unproject_position(moored.position)
				if not _covered(at, reserved):
					overlay.moored.append(at)
	overlay.ring = Rect2()
	# 定稿帧 09：侦察选格时，鼠标停在框内的船上就给它套金圈（点下去就是查看这艘）。
	var ringed: int = target_uid if target_uid >= 0 else scout_target(_pointer)
	if ringed >= 0:
		var ship: Hd2dSeaShip = _ship(ringed)
		if ship != null and ship.visible and not camera.is_position_behind(ship.position):
			overlay.ring = Hd2dSeaFleetPick.ring_rect(
				camera, ship, ship.length_cells * view.cell_size
			)
			overlay.ring_hostile = target_hostile if target_uid >= 0 else false
			overlay.ring_alpha = ship.opacity
	overlay.route = PackedVector2Array()
	overlay.safe_curve = PackedVector2Array()
	overlay.destination = Vector2(-1, -1)
	overlay.night = view.daylight.night_amount() if view.daylight != null else 0.0
	var marker: Node3D = view.markers.destination if view.markers != null else null
	if marker != null and marker.visible and view.player != null:
		# 3D 贴海面的旧标记缩成零（不改它的显隐，那由视图按寻路管），改由叠层画 N5 与航线虚线。
		marker.scale = Vector3.ZERO
		if view.session != null and view.session.ctx != null:
			_route(marker, reserved)
	overlay.highlight = Rect2()
	var lit: int = listed_port if listed_port >= 0 else _hovered_port
	# 定稿帧 06（N7）：高亮的名牌整块放大、提亮，外圈粗金框；其余名牌复原（主导 11-21 实拍核：原先只多一圈细线）。
	if view.port_labels != null:
		for id: int in view.port_labels.plates:
			var each: Control = view.port_labels.plates[id]
			var on: bool = id == lit
			each.pivot_offset = each.size * 0.5
			each.scale = Vector2.ONE * (PLATE_LIT_SCALE if on else 1.0)
			each.self_modulate = PLATE_LIT_TINT if on else Color.WHITE
	var plate: Control = _plate(lit)
	if plate != null:
		var grown: Vector2 = plate.size * plate.scale
		overlay.highlight = Rect2(plate.position + (plate.size - grown) * 0.5, grown)
	overlay.scout = PackedVector2Array()
	overlay.scout_lines = PackedVector2Array()
	if scout_origin != NO_CELL and scout_size > 0:
		_fill_scout(camera)
	overlay.landing = []
	# 定稿帧 15 分镜：悬停的登陆格高亮。
	var hot: Vector2i = landing_at(_pointer) if landing else NO_CELL
	for cell: Vector2i in landing:
		var at: Dictionary = project(cell_center(cell))
		var spot: Vector2 = at["point"]
		if at["visible"] and not _covered(spot, reserved):
			overlay.landing.append({"point": spot, "ok": landing[cell], "hot": cell == hot})


func _set_helm(camera: Camera3D, reserved: Array[Rect2]) -> void:
	overlay.helm_direction = Vector2.ZERO
	if (
		view.controls == null
		or view.controls.paused
		or view.controls.movement_blocked
		or view._pick != null
		or not view._active
	):
		return
	if view.player == null or camera.is_position_behind(view.player.position):
		return
	var helm: SeaSteering = view.controls.steering
	var vector: Vector2 = helm.aim
	if vector == Vector2.ZERO and view._tween != null and view._tween.is_running():
		vector = helm.facing
	if vector == Vector2.ZERO or vector.dot(view.player.facing()) > 0.99999:
		return
	# 对目标方向作相同的相机投影。用船长估计避让范围，避免逐帧遍历船模顶点。
	var center: Vector3 = view.player.position
	var origin: Vector2 = camera.unproject_position(center)
	var tip: Vector2 = camera.unproject_position(center + Vector3(vector.x, 0, vector.y))
	var direction: Vector2 = origin.direction_to(tip)
	var hull: Rect2 = Hd2dSeaFleetPick.hull_rect(
		camera, center, view.player.length_cells * view.cell_size
	)
	var k: float = Hd2dSeaWayfindingOverlay.scale_k()
	var radius: float = maxf(hull.size.x * 0.55, origin.y - hull.position.y) + 23.0 * k
	var point: Vector2 = origin + direction * radius
	for rect: Rect2 in reserved:
		if rect.grow(18.0 * k).has_point(point):
			return
	overlay.helm_point = point
	overlay.helm_direction = direction


## 侦察框：外框四角（屏幕坐标，顺时针）与内格线（成对的线段端点）。
func _fill_scout(camera: Camera3D) -> void:
	var low: Vector2i = scout_origin
	var high: Vector2i = scout_origin + Vector2i(scout_size, scout_size)
	var corners: Array[Vector2i] = [low, Vector2i(high.x, low.y), high, Vector2i(low.x, high.y)]
	for corner: Vector2i in corners:
		var world: Vector3 = Vector3(corner.x, 0.0, corner.y) * view.cell_size
		if camera.is_position_behind(world):
			overlay.scout = PackedVector2Array()
			return
		overlay.scout.append(camera.unproject_position(world))
	for step: int in range(1, high.x - low.x):
		var x: float = (low.x + step) * view.cell_size
		var y: float = (low.y + step) * view.cell_size
		overlay.scout_lines.append(camera.unproject_position(Vector3(x, 0, low.y * view.cell_size)))
		overlay.scout_lines.append(
			camera.unproject_position(Vector3(x, 0, high.y * view.cell_size))
		)
		overlay.scout_lines.append(camera.unproject_position(Vector3(low.x * view.cell_size, 0, y)))
		overlay.scout_lines.append(
			camera.unproject_position(Vector3(high.x * view.cell_size, 0, y))
		)


## 7. 港名牌避开 HUD 占用区：与贴顶的占用区重叠时推到它下面，与其余的重叠时推到它上面。
func _avoid_plates(reserved: Array[Rect2]) -> void:
	if view.port_labels == null or reserved.is_empty():
		return
	var height: float = overlay.size.y
	for id: int in view.port_labels.shown_ids():
		var plate: Control = _plate(id)
		if plate == null:
			continue
		for rect: Rect2 in reserved:
			var box: Rect2 = Rect2(plate.position, plate.size)
			if not box.intersects(rect):
				continue
			if rect.get_center().y < height * 0.5:
				plate.position.y = rect.end.y + PLATE_GAP
			else:
				plate.position.y = rect.position.y - plate.size.y - PLATE_GAP


static func _covered(point: Vector2, reserved: Array[Rect2]) -> bool:
	for rect: Rect2 in reserved:
		if rect.has_point(point):
			return true
	return false


func _hull(camera: Camera3D, ship: Hd2dSeaShip) -> Rect2:
	return Hd2dSeaFleetPick.hit_rect(camera, ship, ship.length_cells * view.cell_size)


func _ship(uid: int) -> Hd2dSeaShip:
	var hero: Fleet = view.session.ctx.state.player_fleet() if view.session != null else null
	if hero != null and uid == hero.uid:
		return view.player
	return view.fleets.ship_of(uid) if view.fleets != null else null


## 画出来的可见舰队 uid（同 Hd2dSeaFleetPick：只认 list_visible_fleets 里、节点可见的船）。
func _drawn_uids() -> Array[int]:
	var result: Array[int] = []
	var world: WorldService = view.session.ctx.services.world as WorldService
	if world == null:
		return result
	for fleet: Fleet in world.list_visible_fleets():
		var ship: Hd2dSeaShip = view.fleets.ship_of(fleet.uid)
		if ship != null and ship.visible:
			result.append(fleet.uid)
	return result


func _plate(id: int) -> Control:
	if id < 0 or view == null or view.port_labels == null:
		return null
	var plate: Control = view.port_labels.plates.get(id, null)
	return plate
