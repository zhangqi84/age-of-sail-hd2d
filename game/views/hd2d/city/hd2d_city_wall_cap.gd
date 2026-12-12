# RC-073 遗留（主导 2026-10-28 复看掀顶）：挡人的房子檐口以上隐去后，墙是单面薄片，顶上没有截面，
# 一眼看进房里只见一片地面。沿占地一圈在檐口高度补一道朝上的压顶线（宽 WIDTH，用本户墙材质压暗），
# 读起来是墙被横切的截面。平时压在屋面下看不见。
# 墙是单面的，背着镜头的墙（北墙、侧着的墙）看不见，它的压顶线单独飘在半空就像线框（主导复看塞维利亚）：
# 顶点色 alpha 记下这段压顶线所在墙的朝向（FACING_ALPHA），遮挡着色器只在该户掀顶、且这面墙朝着镜头时画它。
class_name Hd2dCityWallCap
extends RefCounted

## 压顶线宽（米，约一道墙厚）。
const WIDTH: float = 0.3
## 压顶线的亮度（乘本户墙色）。
const SHADE: float = 0.55
## 压在檐口以下多少（米）：掀顶只隐去檐口以上，压顶线留着。
const BELOW_CUT: float = 0.01
## 压顶线所在墙的外法线 → 顶点色 alpha（与 hd2d_occluder_fade.gdshader 的 cap_facing 对应；墙面 alpha 为 1）。
const FACING_ALPHA: Dictionary[Vector3, float] = {
	Vector3.BACK: 0.1, Vector3.FORWARD: 0.2, Vector3.LEFT: 0.3, Vector3.RIGHT: 0.4
}


## 给一户补压顶线（四条，转角不重叠）。
static func build(mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House) -> void:
	var y: float = house.eave - BELOW_CUT
	var x0: float = house.wx0
	var x1: float = house.wx1
	var z0: float = house.wz0
	var z1: float = house.wz1
	var width: float = minf(WIDTH, minf(x1 - x0, z1 - z0) * 0.5)
	var tint: Color = house.wall_tint * SHADE
	var material: String = "wall:%s" % house.wall_key
	var strips: Dictionary[Vector3, Rect2] = {
		Vector3.FORWARD: Rect2(x0, z0, x1 - x0, width),
		Vector3.BACK: Rect2(x0, z1 - width, x1 - x0, width),
		Vector3.LEFT: Rect2(x0, z0 + width, width, z1 - z0 - 2.0 * width),
		Vector3.RIGHT: Rect2(x1 - width, z0 + width, width, z1 - z0 - 2.0 * width),
	}
	for facing: Vector3 in strips:
		var strip: Rect2 = strips[facing]
		tint.a = FACING_ALPHA[facing]
		var shades: PackedColorArray = [tint]
		var corners: PackedVector3Array = [
			Vector3(strip.position.x, y, strip.position.y),
			Vector3(strip.end.x, y, strip.position.y),
			Vector3(strip.end.x, y, strip.end.y),
			Vector3(strip.position.x, y, strip.end.y),
		]
		mesh.quad(material, corners, Vector3.UP, shades)
