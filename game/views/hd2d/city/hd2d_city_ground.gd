# hd2d-city.md 第 3、4.1 节：城市地面平面（从 hd2d_city_geometry.gd 拆出）。一张平面覆盖整张地图，
# 逐格占位色与材质层号交给 hd2d_city_ground.gdshader。
# 平面四周各多出 APRON_M 米（城市取景限位的兜底，hd2d.md §6）：地图外取最近的边缘格，主角贴着地图边、
# 画面角上露出一小块地图外时（27 米镜头下最多约 13 米，多在右侧命令列底下），看到的是边缘地面的延续而不是背景色。
class_name Hd2dCityGround
extends RefCounted

const SHADER: Shader = preload("res://game/views/hd2d/city/hd2d_city_ground.gdshader")
const APRON_M: float = 16.0


## image：逐格占位色；layers：逐格材质层号（R 通道 n / 255）与石材标记（G 通道，见着色器）；surfaces：材质贴图，按层号 n − 1 取用；
## map_meters：地图的米数；tile_meters：一张材质覆盖的米数。平面中心对准地图中心。tint：整片地面乘色
## （paving 的 ground_tint，补给港中日压暗加暖、和房子拉开明度；默认白色不变），或本港地面键表
## （Hd2dCityPaving.keys_for）：取其中的 ground_tint 与 ground_macro。
## stone_tint：石材格另用的乘色（印度普通港砖路，主导 2026-11-19），没写时石材格同用 ground_tint。
## ground_macro：[幅度, 每米起伏数]，大尺度明暗起伏（印度普通港，主导 2026-11-14：大片空地太平），默认不起伏。
static func build(
	image: Image,
	layers: Image,
	surfaces: Array[Texture2D],
	map_meters: Vector2,
	tile_meters: float,
	tint: Variant = Color.WHITE
) -> MeshInstance3D:
	var color: Color = tint if tint is Color else Color.WHITE
	var macro: Vector2 = Vector2.ZERO
	var stone: Variant = null
	if tint is Dictionary:
		var keys: Dictionary = tint
		color = Hd2dSceneDesc.color(keys, "ground_tint", Color.WHITE)
		if keys.has("stone_tint"):
			stone = Hd2dSceneDesc.color(keys, "stone_tint", Color.WHITE)
		var raw: Variant = keys.get("ground_macro", [])
		var pair: Array = raw if raw is Array else []
		if pair.size() == 2:
			macro = Vector2(Hd2dCityHouses.real(pair[0]), Hd2dCityHouses.real(pair[1]))
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = map_meters + Vector2.ONE * APRON_M * 2.0
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"cell_colors", ImageTexture.create_from_image(image))
	material.set_shader_parameter(&"cell_layers", ImageTexture.create_from_image(layers))
	material.set_shader_parameter(&"map_meters", map_meters)
	material.set_shader_parameter(&"apron_meters", APRON_M)
	material.set_shader_parameter(&"tile_meters", tile_meters)
	var images: Array[Image] = _surface_images(surfaces)
	material.set_shader_parameter(&"use_materials", not images.is_empty())
	material.set_shader_parameter(&"ground_tint", color)
	material.set_shader_parameter(&"stone_tinted", stone != null)
	if stone != null:
		material.set_shader_parameter(&"stone_tint", stone)
	material.set_shader_parameter(&"macro_amount", macro.x)
	material.set_shader_parameter(&"macro_scale", macro.y)
	if not images.is_empty():
		var array: Texture2DArray = Texture2DArray.new()
		array.create_from_images(images)
		material.set_shader_parameter(&"materials", array)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Ground"
	node.mesh = mesh
	node.material_override = material
	node.position = Vector3(map_meters.x * 0.5, 0.0, map_meters.y * 0.5)
	return node


## 地面材质贴图数组的各层（RGBA8、统一成第一张的尺寸）。像素取解析器留下的解码 Image（RC-409：搭建线程里
## 不 get_image）；线程里有一张取不到就整组放弃，地面退回不铺材质（守卫已记 ERROR，正常路径走不到）。
static func _surface_images(surfaces: Array[Texture2D]) -> Array[Image]:
	var images: Array[Image] = []
	if surfaces.is_empty():
		return images
	var tile: Vector2i = surfaces[0].get_size()
	for surface: Texture2D in surfaces:
		var pixels: Image = WorkerSyncGuard.pixels(surface, "ground.surface")
		if pixels == null:
			images.clear()
			return images
		var copy: Image = pixels.duplicate() as Image
		copy.convert(Image.FORMAT_RGBA8)
		if copy.get_size() != tile:
			copy.resize(tile.x, tile.y, Image.INTERPOLATE_NEAREST)
		images.append(copy)
	return images


## 城市几何的地面平面：按本港地面键（Hd2dCityPaving.keys_for）建平面，再设斑驳、墙根阴湿带与分界扰动（apply_extras）。
static func for_city(
	geometry: Hd2dCityGeometry, image: Image, layers: Image, textures: Array[Texture2D]
) -> MeshInstance3D:
	var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
	var node: MeshInstance3D = build(
		image,
		layers,
		textures,
		Vector2(geometry.map.width, geometry.map.height) * geometry.cell_size,
		Hd2dCityGeometry.TILE_METERS * geometry.cell_size,
		keys
	)
	# 斑驳只落在空地（back 键）那一层（主导 2026-11-22 第二版：街面不斑驳，斑驳用同色系深浅、不混别的贴图）。
	var open: Texture2D = geometry.art_texture("mat", Hd2dSceneDesc.text(keys, "back", ""))
	apply_extras(node, keys, textures.find(open) + 1 if open != null else 0)
	var street: Texture2D = geometry.art_texture("mat", Hd2dSceneDesc.text(keys, "street", ""))
	apply_street_look(node, keys, textures.find(street) + 1 if street != null else 0)
	var spec: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "pavement")
	if not spec.is_empty():
		var id: StringName = StringName(Hd2dSceneDesc.text(spec, "texture", ""))
		var plan: Texture2D = Hd2dCityArt.texture(geometry, id)
		if plan != null:
			var material: ShaderMaterial = node.material_override as ShaderMaterial
			var extent: Vector2 = Vector2(
				Hd2dSceneDesc.number(spec, "width", 1.0), Hd2dSceneDesc.number(spec, "depth", 1.0)
			)
			material.set_shader_parameter(&"district", plan)
			material.set_shader_parameter(&"district_size", extent)
			material.set_shader_parameter(
				&"district_origin", Vector2(Hd2dCityCastle._origin(geometry))
			)
	var dry: Dictionary = Hd2dSceneDesc.section(keys, "dry")
	var grass: Texture2D = geometry.art_texture("mat", Hd2dSceneDesc.text(dry, "key", ""))
	apply_dry(
		node,
		dry,
		textures.find(grass) + 1 if grass != null else 0,
		textures.find(open) + 1 if open != null else 0
	)
	return node


## RC-051 第二轮 b（主导 2026-11-22 第二版：主街黄绿草地格改成与空地同色相、略暗的干草，边缘软过渡）：
## dry {key, shade, detail, lum, fade}：key 那层（原版草地格）改用空地层 open_layer 的贴图乘 shade，按草地贴图明暗
## 相对平均明度 lum 留 detail 的纹理；与空地交界按占比渐变加 fade 幅度噪声。
static func apply_dry(
	node: MeshInstance3D, dry: Dictionary, dry_layer: int, open_layer: int
) -> void:
	var material: ShaderMaterial = node.material_override as ShaderMaterial
	if material == null or dry_layer <= 0 or open_layer <= 0:
		return
	material.set_shader_parameter(&"dry_layer", dry_layer)
	material.set_shader_parameter(&"dry_base", open_layer)
	material.set_shader_parameter(&"dry_shade", Hd2dSceneDesc.number(dry, "shade", 1.0))
	material.set_shader_parameter(&"dry_detail", Hd2dSceneDesc.number(dry, "detail", 0.5))
	material.set_shader_parameter(&"dry_lum", Hd2dSceneDesc.number(dry, "lum", 0.6))
	material.set_shader_parameter(&"dry_fade", Hd2dSceneDesc.number(dry, "fade", 0.0))


## 第三版（主导 2026-11-22：卵石在日照下发白、边缘像撕破）：street_look {tint, fade} 设街面层的压暗色与渐隐噪声幅度。
static func apply_street_look(node: MeshInstance3D, keys: Dictionary, street_layer: int) -> void:
	var material: ShaderMaterial = node.material_override as ShaderMaterial
	var look: Dictionary = Hd2dSceneDesc.section(keys, "street_look")
	if material == null or street_layer <= 0 or look.is_empty():
		return
	material.set_shader_parameter(&"street_layer", street_layer)
	material.set_shader_parameter(
		&"street_tint", Color(Hd2dSceneDesc.text(look, "tint", "#ffffff"))
	)
	material.set_shader_parameter(&"street_fade", Hd2dSceneDesc.number(look, "fade", 0.0))


## RC-051 第二轮（奥斯曼区）：本港地面键里的 mottle {amount, scale}（空地层 open_layer 上同一贴图的深浅起伏）、
## damp [离墙格数, 压暗到] 与 edge [分界扰动格数, 每米起伏数]（街面与空地的不规则过渡），设到地面材质上。
static func apply_extras(node: MeshInstance3D, keys: Dictionary, open_layer: int) -> void:
	var material: ShaderMaterial = node.material_override as ShaderMaterial
	if material == null:
		return
	var mottle: Dictionary = Hd2dSceneDesc.section(keys, "mottle")
	if open_layer > 0 and not mottle.is_empty():
		material.set_shader_parameter(&"mottle_layer", open_layer)
		material.set_shader_parameter(&"mottle_amount", Hd2dSceneDesc.number(mottle, "amount", 0.0))
		material.set_shader_parameter(&"mottle_scale", Hd2dSceneDesc.number(mottle, "scale", 0.15))
	var raw: Variant = keys.get("damp", [])
	var damp: Array = raw if raw is Array else []
	if damp.size() == 2:
		material.set_shader_parameter(&"damp_cells", Hd2dCityHouses.real(damp[0]))
		material.set_shader_parameter(&"damp_shade", Hd2dCityHouses.real(damp[1]))
	var raw_edge: Variant = keys.get("edge", [])
	var edge: Array = raw_edge if raw_edge is Array else []
	if edge.size() == 2:
		material.set_shader_parameter(&"edge_wobble", Hd2dCityHouses.real(edge[0]))
		material.set_shader_parameter(&"wobble_scale", Hd2dCityHouses.real(edge[1]))


## 盒体脚下的格（分户建筑占地与留存盒体；平时压在屋顶、盒体下，挡人的房子掀顶时露出来，原来没有材质，是素色占位色）：
## 给了 yard_layer（庭院地砖的层号）时一律铺它，按石材直边；否则取离它最近的有材质地面格的层号与石材标记
## （多源广度优先，四邻）。B 通道记 255，着色器按室内压暗。
static func fill_indoor(layers: Image, covered: Callable, yard_layer: int = 0) -> void:
	var size: Vector2i = layers.get_size()
	var queue: Array[Vector2i] = []
	for y: int in size.y:
		for x: int in size.x:
			var cell: Vector2i = Vector2i(x, y)
			var empty: bool = layers.get_pixelv(cell).r == 0.0
			if yard_layer > 0 and empty and covered.call(cell):
				layers.set_pixelv(cell, Color8(yard_layer, 1, 255))
			elif not empty and not covered.call(cell):
				queue.append(cell)
	if yard_layer > 0:
		return
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		var source: Color = layers.get_pixelv(cell)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y:
				continue
			if layers.get_pixelv(next).r > 0.0 or not covered.call(next):
				continue
			layers.set_pixelv(next, Color(source.r, source.g, 1.0))
			queue.append(next)
