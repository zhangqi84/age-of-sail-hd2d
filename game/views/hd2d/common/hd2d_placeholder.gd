# hd2d.md §11.2「缺图的开发期占位」：程序生成的灰盒、纯色材质与人物/船只剪影，不读任何原版图像。
# 每个占位键只诊断一次 view.hd2d_placeholder；严格模式的缺图仍由 ArtResolver 记 art.strict_missing。
class_name Hd2dPlaceholder
extends RefCounted

const OUTLINE: Color = Color("422815")
static var _warned: Dictionary = {}
static var _materials: Dictionary = {}
static var _textures: Dictionary = {}
## 城市几何在后台线程搭建（hd2d_city_view.gd），主线程同时在建人物剪影，静态缓存要加锁。Mutex 可重入。
static var _lock: Mutex = Mutex.new()


static func warn(key: StringName, data: Dictionary = {}) -> void:
	_lock.lock()
	_warn(key, data)
	_lock.unlock()


static func _warn(key: StringName, data: Dictionary = {}) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	var payload: Dictionary = data.duplicate()
	payload["key"] = key
	Diagnostics.warn(&"view.hd2d_placeholder", payload)


static func material(color: Color) -> StandardMaterial3D:
	_lock.lock()
	var result: StandardMaterial3D = _material(color)
	_lock.unlock()
	return result


static func _material(color: Color) -> StandardMaterial3D:
	var key: String = color.to_html()
	if _materials.has(key):
		return _materials[key]
	var result: StandardMaterial3D = StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.9
	result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_materials[key] = result
	return result


## 人物或船只的剪影：纯色身体、1 像素描边、朝向箭头（方向只用于显示）。
## 尺寸按 64 像素/米：人物 128×128 画布、身高约 96 像素；船只更宽。
static func figure(color: Color, size: Vector2i = Vector2i(128, 128)) -> Texture2D:
	_lock.lock()
	var result: Texture2D = _figure(color, size)
	_lock.unlock()
	return result


static func _figure(color: Color, size: Vector2i = Vector2i(128, 128)) -> Texture2D:
	var key: String = "%s:%d:%d" % [color.to_html(), size.x, size.y]
	if _textures.has(key):
		return _textures[key]
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var body: Rect2i = Rect2i(
		Vector2i(size.x * 3 / 8, size.y / 4), Vector2i(size.x / 4, size.y * 3 / 4 - 1)
	)
	image.fill_rect(body.grow(1), OUTLINE)
	image.fill_rect(body, color)
	var head: Rect2i = Rect2i(
		Vector2i(size.x * 7 / 16, size.y / 4 - size.y / 8), Vector2i(size.x / 8, size.y / 8)
	)
	image.fill_rect(head.grow(1), OUTLINE)
	image.fill_rect(head, color.lightened(0.3))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_textures[key] = texture
	return texture


## 海上与海战的船只剪影：船身 + 桅帆，宽于人物。
static func ship(color: Color) -> Texture2D:
	_lock.lock()
	var result: Texture2D = _ship(color)
	_lock.unlock()
	return result


static func _ship(color: Color) -> Texture2D:
	var key: String = "ship:%s" % color.to_html()
	if _textures.has(key):
		return _textures[key]
	var image: Image = Image.create(128, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var hull: Rect2i = Rect2i(16, 88, 96, 32)
	image.fill_rect(hull.grow(1), OUTLINE)
	image.fill_rect(hull, color.darkened(0.35))
	var sail: Rect2i = Rect2i(40, 24, 48, 56)
	image.fill_rect(sail.grow(1), OUTLINE)
	image.fill_rect(sail, color)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_textures[key] = texture
	return texture


## 一组同材质的盒子合成一个 MultiMesh 节点（§7：不逐格建节点）。
static func boxes(
	transforms: Array[Transform3D], color: Color, box: Vector3 = Vector3.ONE
) -> MultiMeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = box
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for index: int in transforms.size():
		multi.set_instance_transform(index, transforms[index])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material(color)
	return node


## 平铺地面：一个平面网格，按格数缩放。
static func ground(size: Vector2, color: Color) -> MeshInstance3D:
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = size
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(color)
	node.position = Vector3(size.x * 0.5, 0.0, size.y * 0.5)
	return node


## 选格标记：贴地的薄框。
static func marker(color: Color, size: float = 1.0) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(size * 0.9, 0.04, size * 0.9)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	var unshaded: StandardMaterial3D = StandardMaterial3D.new()
	unshaded.albedo_color = color
	unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	unshaded.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	node.material_override = unshaded
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
