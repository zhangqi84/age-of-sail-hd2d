# RC-433：单挑镜头到两名人物之间有没有挡着的几何。剧情单挑借城市侧视取景时据此决定要不要换站位，
# 守门用例也用它逐港核。两人按甲板读招三档距离（Hd2dDuelView.DECK_HALF_GAPS）各取身体左中右、四个高度，
# 从镜头打线段，先用包围盒预筛，再按三角面判定；命中点要比人物所在的竖面（z=0）更靠镜头才算挡。
# 只读节点树，不要求节点已入树（世界变换按父链自己乘）。
class_name Hd2dDuelSight
extends RefCounted

## 与单挑视图 board.stage.focus_on 一致。
const FOCUS: Vector3 = Vector3(0, 0.8, 0)
const HEIGHTS: Array[float] = [0.4, 0.9, 1.4, 1.8]
const OFFSETS: Array[float] = [-0.25, 0.0, 0.25]
## 贴在人身后的道具、院墙与人物同面，不在镜头与人之间。
const FRONT_EPSILON: float = 0.05

var camera: Vector3
var _faces: Dictionary = {}


## camera_desc：单挑场景描述的 camera 段（pitch_degrees、distance）。
func _init(camera_desc: Dictionary) -> void:
	var pitch: float = deg_to_rad(Hd2dSceneDesc.number(camera_desc, "pitch_degrees", 12.0))
	var distance: float = Hd2dSceneDesc.number(camera_desc, "distance", 8.0)
	camera = FOCUS + Vector3(0, sin(pitch), cos(pitch)) * distance


## 取样点（单挑中心为原点）。
static func targets() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for gap: float in Hd2dDuelView.DECK_HALF_GAPS:
		for sign_x: float in [-1.0, 1.0]:
			for dx: float in OFFSETS:
				for height: float in HEIGHTS:
					out.append(Vector3(sign_x * gap + dx, height, 0.0))
	return out


## 挡住人物的节点（相对 root 的路径）→ 一个命中点；空表为不挡。root 的原点是单挑中心。
func occluders(root: Node3D) -> Dictionary:
	var found: Dictionary = {}
	var shapes: Array = _shapes(root)
	for target: Vector3 in targets():
		for shape: Array in shapes:
			var box: AABB = shape[0]
			if not box.intersects_segment(camera, target):
				continue
			var place: Transform3D = shape[2]
			var mesh: Mesh = shape[3]
			var point: Variant = _hit(place, mesh, target)
			if point == null:
				continue
			var at: Vector3 = point
			if at.z > FRONT_EPSILON:
				found[shape[1]] = at
	return found


func _hit(place: Transform3D, mesh: Mesh, target: Vector3) -> Variant:
	var inverse: Transform3D = place.affine_inverse()
	var a: Vector3 = inverse * camera
	var b: Vector3 = inverse * target
	if not _faces.has(mesh):
		_faces[mesh] = mesh.get_faces()
	var faces: PackedVector3Array = _faces[mesh]
	for index: int in range(0, faces.size(), 3):
		var point: Variant = Geometry3D.segment_intersects_triangle(
			a, b, faces[index], faces[index + 1], faces[index + 2]
		)
		if point != null:
			var local: Vector3 = point
			return place * local
	return null


## 可见几何：[包围盒, 路径, 变换, 网格]，都在 root 坐标系里（多重网格按实例展开）。
static func _shapes(root: Node3D) -> Array:
	var out: Array = []
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var place: Transform3D = item[1]
		for child: Node in node.get_children():
			if child is Node3D:
				var child_3d: Node3D = child
				if child_3d.visible:
					stack.append([child_3d, place * child_3d.transform])
		if node is MultiMeshInstance3D:
			var multi: MultiMeshInstance3D = node
			if multi.multimesh == null or multi.multimesh.mesh == null:
				continue
			var mesh: Mesh = multi.multimesh.mesh
			for index: int in multi.multimesh.instance_count:
				var at: Transform3D = place * multi.multimesh.get_instance_transform(index)
				out.append([at * mesh.get_aabb(), str(root.get_path_to(multi)), at, mesh])
		elif node is MeshInstance3D:
			var single: MeshInstance3D = node
			if single.mesh != null:
				out.append(
					[
						place * single.mesh.get_aabb(),
						str(root.get_path_to(single)),
						place,
						single.mesh
					]
				)
	return out
