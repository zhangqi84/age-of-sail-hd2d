# 接舷演出的程序化部件（主线二打磨第一档“接舷三段”，用户 2026-10-26 选定）：
# 抓钩绳索（从攻方抛到守方、抛物线下垂、随后收紧）与刀光闪点（加色短闪，随机角度）。
# 人群烟尘用 BattleFxParticles 的炮烟（灰白、低矮）；原 B1 序列帧 boarding 只在没有粒子时退回使用。
# 只是画面，随机数用事件双方编号散列，不碰规则随机流。
class_name BattleBoardingFx
extends RefCounted

const ROPE_COLOR: Color = Color("3b2a1a")
const SLASH_COLOR: Color = Color(1.6, 1.45, 1.1)

static var _slash_texture: ImageTexture
## RC-412：绳子各段共用一份材质与按粗细缓存的单位高圆柱（段长靠沿轴缩放），不再每段现建。
static var _rope_material: StandardMaterial3D
static var _rope_meshes: Dictionary = {}


## 一根抓钩绳：from → to 的折线（segments 段），中段下垂 sag（世界单位），粗 radius。返回挂好网格的节点。
static func rope(
	from: Vector3, to: Vector3, sag: float, radius: float, segments: int = 8
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "GrappleRope"
	var material: StandardMaterial3D = _material()
	var mesh: CylinderMesh = _segment(radius)
	var previous: Vector3 = from
	for index: int in range(1, segments + 1):
		var weight: float = float(index) / segments
		var point: Vector3 = from.lerp(to, weight) - Vector3(0.0, sin(weight * PI) * sag, 0.0)
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.mesh = mesh
		piece.material_override = material
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.position = previous.lerp(point, 0.5)
		var axis: Vector3 = (point - previous).normalized()
		var turn: Basis = Basis.IDENTITY
		if axis.length_squared() > 1e-6 and absf(axis.dot(Vector3.UP)) < 0.999:
			turn = Basis(Quaternion(Vector3.UP, axis))
		# 单位高圆柱沿自身轴拉到段长：与原先按段长现建的圆柱同形。
		piece.basis = turn * Basis.from_scale(Vector3(1.0, previous.distance_to(point), 1.0))
		root.add_child(piece)
		previous = point
	return root


static func _material() -> StandardMaterial3D:
	if _rope_material == null:
		_rope_material = StandardMaterial3D.new()
		_rope_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rope_material.albedo_color = ROPE_COLOR
	return _rope_material


static func _segment(radius: float) -> CylinderMesh:
	if not _rope_meshes.has(radius):
		var mesh: CylinderMesh = CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = 1.0
		mesh.radial_segments = 4
		mesh.rings = 1
		_rope_meshes[radius] = mesh
	return _rope_meshes[radius]


## 一道刀光：加色的细长亮条，angle 为画面内角度（弧度），length 为长度（世界单位）。
static func slash(length: float, angle: float) -> Sprite3D:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.name = "Slash"
	sprite.texture = _texture()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.no_depth_test = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sprite.modulate = SLASH_COLOR
	sprite.pixel_size = length / _slash_texture.get_width()
	sprite.rotation.z = angle
	sprite.render_priority = 2
	return sprite


static func _texture() -> ImageTexture:
	if _slash_texture != null:
		return _slash_texture
	var width: int = 96
	var height: int = 12
	var image: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for x: int in width:
		# 两头尖、中间亮：沿长度做正弦包络，横向高斯。
		var along: float = sin(PI * float(x) / (width - 1))
		for y: int in height:
			var across: float = (y - (height - 1) * 0.5) / (height * 0.5)
			var value: float = along * exp(-across * across * 4.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(value, 0.0, 1.0)))
	_slash_texture = ImageTexture.create_from_image(image)
	return _slash_texture
