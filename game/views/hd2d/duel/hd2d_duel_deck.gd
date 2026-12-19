# hd2d-battle.md §4.4：海战接舷单挑的甲板舞台。按单挑场景描述的 deck 段，用 hd2d:duel:stage:{key} 六件拼装：
# - deck 甲板木板（地面，256 像素无缝平铺）、hull 船舷内侧（后方的船舷墙）、rail 栏杆贴花（贴在船舷墙前、横向平铺）；
# - mast 桅杆根部与缆绳桩、props 甲板杂物图集（4 格）：竖直贴片，正对侧视镜头；
# - rigging 索具绳网：前景贴片，靠镜头一侧，由景深虚化。
# 尺度：材质 deck.texels_per_meter 像素/米（规格 128）。单挑中心在原点，人物沿 x 轴相对站立，镜头从 +z 看过来。
# 某件素材未入库时：甲板与船舷墙用占位色，其余几件不画；缺图经 ArtResolver 解析（严格模式能报出），
# 并记一次占位诊断。
# 远景（主线二打磨第一档，用户 2026-10-26 选定）：栏杆后是程序画的海面与渐变天空；可选的对面船舷 far_ship
# （hd2d:duel:stage:far_ship）立在远处海面上，没有图时不画、也不记占位。甲板向镜头一侧多铺 front 米，
# 画面下沿不再露出底色。
class_name Hd2dDuelDeck
extends RefCounted

const KEYS: Array[StringName] = [&"deck", &"hull", &"rail", &"mast", &"rigging", &"props"]
const DECK_COLOR: Color = Color("8a6a48")
const HULL_COLOR: Color = Color("6b4f36")
## 杂物图集一格的像素边长（512×128，4 格）。
const PROP_CELL: int = 128
const PROP_CELLS: int = 4
## 海面在甲板下方的高度（米）。
const SEA_LEVEL: float = -1.6

var width: float = 10.0
var depth: float = 5.0
var bulwark_height: float = 1.0
var texels_per_meter: float = 128.0
## 甲板向镜头一侧多铺的长度（米）：镜头下沿落在甲板以内。
var front: float = 3.0
## 远景：海面颜色、天空自地平线到顶的两色，对面船舷离船舷墙的距离（米）与缩放。
var sea_color: Color = Color("3f6f8c")
var sky_horizon: Color = Color("cfdde6")
var sky_top: Color = Color("7fa5c2")
var far_ship_distance: float = 9.0
var far_ship_scale: float = 1.0
var mast_at: Vector2 = Vector2(-4.2, -1.9)
var rigging_at: Vector2 = Vector2(4.0, 2.6)
## 每项 Vector3(格号, x, z)。
var props: Array[Vector3] = []
## 解析到的贴图（键 → Texture2D，缺失时不在表内）。
var textures: Dictionary = {}


func _init(deck: Dictionary = {}) -> void:
	width = Hd2dSceneDesc.number(deck, "width", width)
	depth = Hd2dSceneDesc.number(deck, "depth", depth)
	bulwark_height = Hd2dSceneDesc.number(deck, "bulwark_height", bulwark_height)
	texels_per_meter = Hd2dSceneDesc.number(deck, "texels_per_meter", texels_per_meter)
	front = Hd2dSceneDesc.number(deck, "front", front)
	var backdrop: Dictionary = Hd2dSceneDesc.section(deck, "backdrop")
	sea_color = Hd2dSceneDesc.color(backdrop, "sea", sea_color)
	sky_horizon = Hd2dSceneDesc.color(backdrop, "sky_horizon", sky_horizon)
	sky_top = Hd2dSceneDesc.color(backdrop, "sky_top", sky_top)
	far_ship_distance = Hd2dSceneDesc.number(backdrop, "far_ship_distance", far_ship_distance)
	far_ship_scale = Hd2dSceneDesc.number(backdrop, "far_ship_scale", far_ship_scale)
	var mast: Dictionary = Hd2dSceneDesc.section(deck, "mast")
	mast_at = Vector2(
		Hd2dSceneDesc.number(mast, "x", mast_at.x), Hd2dSceneDesc.number(mast, "z", mast_at.y)
	)
	var rigging: Dictionary = Hd2dSceneDesc.section(deck, "rigging")
	rigging_at = Vector2(
		Hd2dSceneDesc.number(rigging, "x", rigging_at.x),
		Hd2dSceneDesc.number(rigging, "z", rigging_at.y)
	)
	var raw: Variant = deck.get("props")
	if raw is Array:
		var rows: Array = raw
		for row: Variant in rows:
			if row is Dictionary:
				var entry: Dictionary = row
				props.append(
					Vector3(
						Hd2dSceneDesc.number(entry, "cell", 0.0),
						Hd2dSceneDesc.number(entry, "x", 0.0),
						Hd2dSceneDesc.number(entry, "z", 0.0)
					)
				)


## 解析六件贴图并搭好舞台节点（名为 DuelDeck）。resolver 为 null 时全用占位。
func build(resolver: ArtResolver) -> Node3D:
	textures.clear()
	var missing: Array[StringName] = []
	for key: StringName in KEYS:
		var texture: Texture2D = null
		if resolver != null:
			texture = resolver.resolve(StringName("hd2d:duel:stage:%s" % key), &"hd2d") as Texture2D
		if texture != null:
			textures[key] = texture
		else:
			missing.append(key)
	if not missing.is_empty():
		Hd2dPlaceholder.warn(&"duel_stage", {"missing": missing})
	var far_ship: Texture2D = null
	if resolver != null and not resolver.asset_path(&"hd2d:duel:stage:far_ship").is_empty():
		far_ship = resolver.resolve(&"hd2d:duel:stage:far_ship", &"hd2d") as Texture2D
	var root: Node3D = Node3D.new()
	root.name = "DuelDeck"
	root.add_child(_sky())
	root.add_child(_sea())
	if far_ship != null:
		var ship: Sprite3D = _standee(
			&"FarShip", far_ship, Vector2(0.0, -depth / 2.0 - far_ship_distance), Rect2()
		)
		ship.pixel_size = far_ship_scale / texels_per_meter
		ship.position.y = SEA_LEVEL
		ship.shaded = false
		ship.modulate = sky_horizon.lerp(Color.WHITE, 0.55)
		ship.set_meta(&"day_tint", ship.modulate)
		root.add_child(ship)
	root.add_child(_floor())
	root.add_child(_bulwark())
	if textures.has(&"rail"):
		root.add_child(_rail())
	if textures.has(&"mast"):
		var mast: Texture2D = textures[&"mast"]
		root.add_child(_standee(&"Mast", mast, mast_at, Rect2()))
	if textures.has(&"props"):
		var atlas: Texture2D = textures[&"props"]
		for index: int in props.size():
			var entry: Vector3 = props[index]
			var cell: int = clampi(int(entry.x), 0, PROP_CELLS - 1)
			var region: Rect2 = Rect2(cell * PROP_CELL, 0, PROP_CELL, PROP_CELL)
			var label: StringName = StringName("Prop%d" % index)
			root.add_child(_standee(label, atlas, Vector2(entry.y, entry.z), region))
	if textures.has(&"rigging"):
		var rigging: Texture2D = textures[&"rigging"]
		root.add_child(_standee(&"Rigging", rigging, rigging_at, Rect2()))
	return root


## 甲板地面：有木板材质时按像素密度平铺，没有时为占位色。
func _floor() -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Deck"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(width, depth + front)
	node.mesh = plane
	node.position = Vector3(0.0, 0.0, front / 2.0)
	node.material_override = _tiled(&"deck", DECK_COLOR, plane.size)
	return node


## 远景海面：船舷墙后方一大片平面，不受光，远处略淡（缓和地平线的硬边）。
func _sea() -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Sea"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(400.0, 300.0)
	node.mesh = plane
	node.position = Vector3(0.0, SEA_LEVEL, -depth / 2.0 - 150.0)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, sky_horizon.lerp(sea_color, 0.55))
	gradient.set_color(1, sea_color)
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	texture.width = 4
	texture.height = 64
	material.albedo_texture = texture
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## 天空：远处一块竖板，自地平线的浅色渐变到顶部的蓝。
func _sky() -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Sky"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(600.0, 160.0)
	node.mesh = quad
	node.position = Vector3(0.0, SEA_LEVEL + 80.0, -depth / 2.0 - 300.0)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, sky_top)
	gradient.set_color(1, sky_horizon)
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	texture.width = 4
	texture.height = 64
	material.albedo_texture = texture
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## 后方船舷墙（船舷内侧材质），立在甲板远端。
func _bulwark() -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Hull"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(width, bulwark_height)
	node.mesh = quad
	node.position = Vector3(0.0, bulwark_height / 2.0, -depth / 2.0)
	node.material_override = _tiled(&"hull", HULL_COLOR, quad.size)
	return node


## 栏杆贴花：贴在船舷墙前一点，下沿与墙顶齐平往下，横向平铺。
func _rail() -> MeshInstance3D:
	var texture: Texture2D = textures[&"rail"]
	var height: float = texture.get_height() / texels_per_meter
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Rail"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(width, height)
	node.mesh = quad
	node.position = Vector3(0.0, bulwark_height + height / 2.0, -depth / 2.0 + 0.02)
	var material: StandardMaterial3D = _material(texture)
	material.uv1_scale = Vector3(width * texels_per_meter / texture.get_width(), 1.0, 1.0)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	node.material_override = material
	return node


## 竖直贴片（桅杆、杂物、索具）：底边中点落在 (x, 0, z)，正对侧视镜头。
func _standee(label: StringName, texture: Texture2D, at: Vector2, region: Rect2) -> Sprite3D:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.name = label
	sprite.texture = texture
	if region.has_area():
		sprite.region_enabled = true
		sprite.region_rect = region
	sprite.pixel_size = 1.0 / texels_per_meter
	sprite.centered = true
	var tall: float = region.size.y if region.has_area() else float(texture.get_height())
	sprite.offset = Vector2(0.0, tall / 2.0)
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = true
	sprite.position = Vector3(at.x, 0.0, at.y)
	return sprite


func _tiled(key: StringName, fallback: Color, size: Vector2) -> Material:
	if not textures.has(key):
		return Hd2dPlaceholder.material(fallback)
	var texture: Texture2D = textures[key]
	var material: StandardMaterial3D = _material(texture)
	material.uv1_scale = Vector3(
		size.x * texels_per_meter / texture.get_width(),
		size.y * texels_per_meter / texture.get_height(),
		1.0
	)
	return material


func _material(texture: Texture2D) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = texture
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	material.texture_repeat = true
	return material
