# RC-118（RCW-0061）：海上地图选格（侦察等）按画出来的船体命中。舰队格是 2×2 船位的左上格，船画在占地中心
# （Hd2dSeaFleetLayer.ship_point）再加格内分数偏移，点船身按落点取整多半落到右边、下边的相邻格，
# 侦察就报“连个船影都看不见”。点到画出来的某艘船（船体连帆在屏幕上的投影框）时改取那支舰队的格，
# 点不到船时照旧按落点取格。只读视图节点与 core 的可见舰队表，不改规则状态。
# 用户 2026-11-08：自己的旗舰也按船体命中，与别的船投影重叠时偏向旗舰（侦察据此提示“那是我们自己的船”）：
# 重叠处取投影中心最近的一艘，旗舰的距离按 FLAGSHIP_BIAS 打折；点在别的船身中心时仍取那艘。
class_name Hd2dSeaFleetPick
extends RefCounted

## 船体半长取船长的这个比例；帆顶高约为船长的 TOP_SHARE（米按格换算）。
const HALF_SHARE: float = 0.5
const TOP_SHARE: float = 0.7
## 船身在屏幕上的半宽不小于这么多像素（远景、小船也好点）。
const MIN_HALF_PIXELS: float = 12.0
## 投影重叠时旗舰的中心距离乘这个系数再比远近。
const FLAGSHIP_BIAS: float = 0.75
## 目标圈（定稿帧 09 竖椭圆）：船模网格投影外接框的放大倍数——画的是外接框的内切椭圆，
## 放大一些让帆角、船头船尾都落在圈里（实拍核过）。
const RING_SPAN: float = 1.25

## 网格的去重顶点（模型空间），按网格缓存：目标圈每帧投影实际顶点，不用包围盒的角（桅杆在船中部，
## 包围盒会把桅高和船头拼成一个空角，船头朝上时把圈顶撑高一截，实拍核过）。
static var _vertices: Dictionary[Mesh, PackedVector3Array] = {}


## 地图选格时屏幕点 screen_pos 对应的格：点中画出来的船取该舰队的格（多艘重叠取投影中心最近的），否则同 pick_cell。
static func cell(view: Hd2dSeaView, screen_pos: Vector2) -> Vector2i:
	var hit: Vector2i = fleet_cell(view, screen_pos)
	return hit if hit.x >= 0 else view.pick_cell(screen_pos)


## 屏幕点落在哪支画出来的舰队船体上（含自己旗舰），返回舰队格；没点中返回 (-1, -1)。
static func fleet_cell(view: Hd2dSeaView, screen_pos: Vector2) -> Vector2i:
	var hit: Fleet = fleet_at(view, screen_pos)
	return NpcRules.position(hit) if hit != null else Vector2i(-1, -1)


## 屏幕点点中的舰队（含自己旗舰）；没点中为 null。重叠时取投影中心最近的一艘，旗舰距离打折。
## RC-118（RCW-0209）：同一格常有多支舰队（停港船都在港口格），侦察要知道点的是哪一艘。
static func fleet_at(view: Hd2dSeaView, screen_pos: Vector2) -> Fleet:
	if view.stage == null or view.fleets == null or view.session == null:
		return null
	var world: WorldService = view.session.ctx.services.world as WorldService
	if world == null:
		return null
	var camera: Camera3D = view.stage.camera()
	var best: Fleet = null
	var nearest: float = INF
	var hero: Fleet = view.session.ctx.state.player_fleet()
	if hero != null and view.player != null and view.player.visible:
		var own: Rect2 = hit_rect(camera, view.player, view.player.length_cells * view.cell_size)
		if own.has_point(screen_pos):
			nearest = screen_pos.distance_to(own.get_center()) * FLAGSHIP_BIAS
			best = hero
	for fleet: Fleet in world.list_visible_fleets():
		var ship: Hd2dSeaShip = view.fleets.ship_of(fleet.uid)
		if ship == null or not ship.visible:
			continue
		var box: Rect2 = hit_rect(camera, ship, ship.length_cells * view.cell_size)
		if not box.has_point(screen_pos):
			continue
		var distance: float = screen_pos.distance_to(box.get_center())
		if distance < nearest:
			nearest = distance
			best = fleet
	return best


## 船体连帆在屏幕上的投影框：左右各半个船长（取镜头横向），上到帆顶，下到水线以下半个半宽。
static func hull_rect(camera: Camera3D, at: Vector3, length: float) -> Rect2:
	if camera.is_position_behind(at):
		return Rect2()
	var center: Vector2 = camera.unproject_position(at)
	var side: Vector3 = camera.global_transform.basis.x.normalized() * length * HALF_SHARE
	var half: float = maxf(MIN_HALF_PIXELS, absf(camera.unproject_position(at + side).x - center.x))
	var top: float = camera.unproject_position(at + Vector3.UP * length * TOP_SHARE).y
	var bottom: float = center.y + half * 0.5
	return Rect2(center.x - half, minf(top, center.y - half * 0.5), half * 2.0, 0.0).expand(
		Vector2(center.x + half, bottom)
	)


## 目标圈的框：船模各网格的实际顶点投到屏幕的外接框，按 RING_SPAN 放大。船朝屏幕上下时是竖框、
## 朝左右时是横框，内切椭圆包住整艘船。没有船模或船模里没有网格（占位剪影）时退回 hull_rect。
static func ring_rect(camera: Camera3D, ship: Hd2dSeaShip, length: float) -> Rect2:
	var box: Rect2 = model_rect(camera, ship)
	if not box.has_area():
		return (
			Rect2()
			if camera.is_position_behind(ship.position)
			else hull_rect(camera, ship.position, length)
		)
	var grow: Vector2 = box.size * (RING_SPAN - 1.0) * 0.5
	return box.grow_individual(grow.x, grow.y, grow.x, grow.y)


## 点船命中框（RC-118 RCW-0209）：hull_rect 并上船模顶点投影外接框。hull_rect 固定按镜头横向取船长、
## 下沿只到中心下方一点，船头朝屏幕上下时船尾下半截落在框外（点“船体下部”报看不见船）；并上实际投影后
## 整艘画出来的船都点得中，远景小船仍有 hull_rect 的最小半宽兜底。
static func hit_rect(camera: Camera3D, ship: Hd2dSeaShip, length: float) -> Rect2:
	var box: Rect2 = hull_rect(camera, ship.position, length)
	var model: Rect2 = model_rect(camera, ship)
	return box.merge(model) if model.has_area() and box.has_area() else box


## 船模各网格实际顶点投到屏幕的外接框；没有船模、没有网格或在镜头后为空框。
static func model_rect(camera: Camera3D, ship: Hd2dSeaShip) -> Rect2:
	var meshes: Array[VisualInstance3D] = []
	if ship.model != null and ship.model.is_inside_tree():
		meshes.assign(ship.model.find_children("*", "VisualInstance3D", true, false))
		if ship.model is VisualInstance3D:
			meshes.append(ship.model as VisualInstance3D)
	if meshes.is_empty() or camera.is_position_behind(ship.global_position):
		return Rect2()
	var box: Rect2 = Rect2()
	var first: bool = true
	for mesh: VisualInstance3D in meshes:
		var xf: Transform3D = mesh.global_transform
		for local: Vector3 in _points_of(mesh):
			var point: Vector2 = camera.unproject_position(xf * local)
			box = Rect2(point, Vector2.ZERO) if first else box.expand(point)
			first = false
	return box


## 网格实例的投影点：有网格取去重顶点（缓存），否则取包围盒 8 个角。
static func _points_of(instance: VisualInstance3D) -> PackedVector3Array:
	var shape: MeshInstance3D = instance as MeshInstance3D
	if shape != null and shape.mesh != null:
		if not _vertices.has(shape.mesh):
			var seen: Dictionary[Vector3, bool] = {}
			for vertex: Vector3 in shape.mesh.get_faces():
				seen[vertex] = true
			_vertices[shape.mesh] = PackedVector3Array(seen.keys())
		return _vertices[shape.mesh]
	var bounds: AABB = instance.get_aabb()
	var corners: PackedVector3Array = PackedVector3Array()
	for corner: int in 8:
		corners.append(bounds.get_endpoint(corner))
	return corners
