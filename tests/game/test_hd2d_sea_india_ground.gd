# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 果阿岸后水田曾出现格线与浅蓝方块。无头核对着色器与正式区块，有渲染器时对照关闭水田的同机位地表。
extends HdReleaseTest

const CHUNKS: String = "res://content/art/hd2d/sea/chunks"
# 果阿港东侧取纯水田，里斯本附近取森林与海岸，均不叠加树木投影。
const GOA: Vector2i = Vector2i(630, 533)
const LISBON: Vector2i = Vector2i(125, 356)

# GUT 启动钩子会切换 user://，在隔离目录补齐渲染器启动时创建的空目录。
static var _shader_cache: String = OS.get_user_data_dir().path_join("shader_cache")


func test_paddy_is_continuous_and_follows_relief() -> void:
	var shader: Shader = Hd2dSeaShared.GROUND_SHADER
	var names: Array[String] = []
	for uniform: Dictionary in shader.get_shader_uniform_list():
		names.append(str(uniform["name"]))
	assert_has(names, "pg_mode", "地表着色器能编译并暴露模式权重")
	var paddy: String = shader.code.get_slice("mode == 4) {", 1).get_slice("} else if", 0)
	assert_string_contains(paddy, "vnoise(")
	assert_string_contains(paddy, "wnrm.y")
	assert_string_contains(paddy, "wpos.y")
	var grid: RegEx = RegEx.create_from_string("\\b(floor|fract|hash|step|sin)\\s*\\(")
	assert_null(grid.search(paddy), "水田不逐格取色、不画硬边或周期条纹")


func test_goa_and_lisbon_ground() -> void:
	if DisplayServer.get_name() != "headless":
		_mirror_directories(_shader_cache, OS.get_user_data_dir().path_join("shader_cache"))
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(CHUNKS)
	var shared: Hd2dSeaShared = Hd2dSeaShared.new(source)
	assert_true(shared.load_all())
	for point: Vector2i in [GOA, LISBON]:
		var path: String = source.path(Hd2dSeaChunkSource.chunk_of(point))
		var resource: Resource = load(path)
		var data: Dictionary = resource.get_meta("chunk")
		var rect: Rect2i = data["rect"]
		var textures: Dictionary = data["tex"]
		var modes: Image = Image.new()
		var png: PackedByteArray = textures["pg_mode"]
		assert_eq(modes.load_png_from_buffer(png), OK)
		var uv: Vector2 = Vector2(point - rect.position) / Vector2(rect.size)
		var mode: Color = modes.get_pixelv(Vector2i(uv * Vector2(modes.get_size())))
		assert_eq(mode, Color(0, 0, 0, 1 if point == GOA else 0), path)
		if DisplayServer.get_name() != "headless":
			await _compare_ground(shared, data, point, modes)


## 用正式扇区网格、材质和高度图俯拍八格，只改测试副本的水田权重。
func _compare_ground(
	shared: Hd2dSeaShared, data: Dictionary, point: Vector2i, modes: Image
) -> void:
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	var rect: Rect2i = data["rect"]
	chunk.rect = Rect2(rect)
	chunk._shared = shared
	chunk._build_materials(data)
	var material: ShaderMaterial = chunk.ground_mat
	chunk.free()
	var view: SubViewport = SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.size = Vector2i(512, 512)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(view)
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.mesh = shared.terrain_mesh(Hd2dSeaQuality.HIGH)
	ground.material_override = material
	ground.position = Vector3(point.x, 0, point.y)
	view.add_child(ground)
	var camera: Camera3D = Camera3D.new()
	camera.set_orthogonal(8.0, 0.1, 20.0)
	camera.position = ground.position + Vector3.UP * 10.0
	camera.rotation.x = -PI * 0.5
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	view.add_child(camera)
	await RenderingServer.frame_post_draw
	var original: Image = view.get_texture().get_image()
	for y: int in modes.get_height():
		for x: int in modes.get_width():
			var color: Color = modes.get_pixel(x, y)
			color.a = 0.0
			modes.set_pixel(x, y, color)
	material.set_shader_parameter("pg_mode", ImageTexture.create_from_image(modes))
	await RenderingServer.frame_post_draw
	var disabled: Image = view.get_texture().get_image()
	var identical: bool = original.get_data() == disabled.get_data()
	assert_false(original.is_invisible(), "地表可见")
	if point == GOA:
		assert_false(identical, "果阿显示水田")
		_check_paddy(original)
	else:
		assert_true(identical, "里斯本关闭水田前后逐像素相同")


## 每格 64 像素。原来的青蓝格与亮田埂会在相邻像素间跳色，湿谷允许偏青但仍以绿色为主。
func _check_paddy(image: Image) -> void:
	var jump: float = 0.0
	var blue: float = 0.0
	var green_min: float = 1.0
	var green_max: float = 0.0
	for y: int in range(1, image.get_height()):
		for x: int in range(1, image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			green_min = minf(green_min, pixel.g)
			green_max = maxf(green_max, pixel.g)
			blue = maxf(blue, pixel.b - pixel.g)
			jump = maxf(jump, absf(pixel.g - image.get_pixel(x - 1, y).g))
			jump = maxf(jump, absf(pixel.g - image.get_pixel(x, y - 1).g))
	assert_gt(green_max - green_min, 0.05, "田色有深浅变化")
	assert_lt(jump, 0.06, "草坡和溪岸没有突变的亮边")
	assert_eq(blue, 0.0, "没有蓝色田块")


func _mirror_directories(source: String, target: String) -> void:
	if source == target or not DirAccess.dir_exists_absolute(source):
		return
	DirAccess.make_dir_recursive_absolute(target)
	for child: String in DirAccess.get_directories_at(source):
		_mirror_directories(source.path_join(child), target.path_join(child))
