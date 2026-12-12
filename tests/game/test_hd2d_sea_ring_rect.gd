# 验收：无（A2 海上定稿帧 09 目标圈：竖椭圆包住整艘船；用户 2026-11-20 定，快捷环、被袭、侦察共用）。
extends GutTest

var _root: Node3D
var _camera: Camera3D


func before_each() -> void:
	_root = Node3D.new()
	add_child_autofree(_root)
	_camera = Camera3D.new()
	_root.add_child(_camera)
	# 海上镜头：从南边高处斜着俯看（屏幕上方是北，-Z）。
	_camera.look_at_from_position(Vector3(0, 12, 8), Vector3.ZERO, Vector3.UP)
	_camera.current = true


func _ship(yaw: float) -> Hd2dSeaShip:
	var ship: Hd2dSeaShip = Hd2dSeaShip.new()
	_root.add_child(ship)
	ship.model = Node3D.new()
	ship.add_child(ship.model)
	ship.model.scale = Vector3.ONE * 2.0
	ship.model.rotation.y = yaw
	# 船模约定船头朝 +X、船长 1：船身加帆的网格包围盒。
	var hull: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(1.0, 0.6, 0.35)
	hull.mesh = box
	hull.position = Vector3(0, 0.3, 0)
	ship.model.add_child(hull)
	return ship


## 船模网格包围盒投到屏幕的外接框都在圈框里，船头、船尾、两舷（包围盒各面中心）落在内切椭圆里。
func _inside(box: Rect2, ship: Hd2dSeaShip) -> bool:
	var mesh: MeshInstance3D = ship.model.get_child(0)
	var bounds: AABB = mesh.get_aabb()
	var xf: Transform3D = mesh.global_transform
	var center: Vector2 = box.get_center()
	var half: Vector2 = box.size * 0.5
	for corner: int in 8:
		if not box.has_point(_camera.unproject_position(xf * bounds.get_endpoint(corner))):
			return false
	var mid: Vector3 = bounds.get_center()
	var reach: Vector3 = bounds.size * 0.5
	for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var d: Vector2 = (_camera.unproject_position(xf * (mid + axis * reach)) - center) / half
		if d.length_squared() > 1.0:
			return false
	return true


## 船头朝北（屏幕上下）：竖椭圆；朝东（屏幕左右）：横椭圆；斜向也包住整艘船。
func test_ring_wraps_whole_ship() -> void:
	var north: Hd2dSeaShip = _ship(PI * 0.5)
	var up: Rect2 = Hd2dSeaFleetPick.ring_rect(_camera, north, 2.0)
	assert_gt(up.size.y, up.size.x, "船头朝上下：竖椭圆 %s" % up)
	assert_true(_inside(up, north), "包住朝北的船")
	var east: Hd2dSeaShip = _ship(0.0)
	var side: Rect2 = Hd2dSeaFleetPick.ring_rect(_camera, east, 2.0)
	assert_gt(side.size.x, side.size.y, "船头朝左右：横椭圆 %s" % side)
	assert_true(_inside(side, east), "包住朝东的船")
	var diagonal: Hd2dSeaShip = _ship(PI * 0.25)
	assert_true(_inside(Hd2dSeaFleetPick.ring_rect(_camera, diagonal, 2.0), diagonal), "斜向")


## 没有船模（占位剪影）时退回点船命中框。
func test_ring_falls_back_without_model() -> void:
	var ship: Hd2dSeaShip = Hd2dSeaShip.new()
	_root.add_child(ship)
	assert_eq(
		Hd2dSeaFleetPick.ring_rect(_camera, ship, 2.0),
		Hd2dSeaFleetPick.hull_rect(_camera, ship.position, 2.0)
	)


## 桅杆在船中部：圈顶只到桅顶的投影，不被“船头 × 桅高”的包围盒空角撑高（实拍 11-21 的缺陷）。
func test_ring_ignores_empty_bounds_corner() -> void:
	var ship: Hd2dSeaShip = _ship(PI * 0.5)
	var mast: MeshInstance3D = MeshInstance3D.new()
	var pole: BoxMesh = BoxMesh.new()
	pole.size = Vector3(0.05, 1.2, 0.05)
	mast.mesh = pole
	mast.position = Vector3(0, 0.6, 0)
	ship.model.add_child(mast)
	var box: Rect2 = Hd2dSeaFleetPick.ring_rect(_camera, ship, 2.0)
	var xf: Transform3D = ship.model.global_transform
	var mast_top: float = _camera.unproject_position(xf * Vector3(0, 1.2, 0)).y
	var phantom: float = _camera.unproject_position(xf * Vector3(0.5, 1.2, 0)).y
	var unscaled: float = box.size.y / Hd2dSeaFleetPick.RING_SPAN
	var top: float = box.get_center().y - unscaled * 0.5
	assert_lt(phantom, mast_top - 1.0, "测试前提：空角比桅顶更靠上")
	assert_lt(top, mast_top + 1.0, "桅顶在框内 %s %s" % [top, mast_top])
	assert_gt(top, phantom + 1.0, "不被空角撑高")
