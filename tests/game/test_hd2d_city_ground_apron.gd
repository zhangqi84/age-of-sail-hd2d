# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# RCW-0282：烘焙地坪不能把东西边缘像素拖满外裙。无头核对采样范围与实港材质，有渲染器时逐像素对照。
extends HdReleaseTest

# GUT 启动钩子切换 user:// 前记下渲染器建好的缓存目录。只在测试目录复建空目录，不复制缓存。
static var _shader_cache: String = OS.get_user_data_dir().path_join("shader_cache")


func test_district_bounds_before_sampling() -> void:
	var source: String = Hd2dCityGround.SHADER.code.replace("\n", "").replace("\t", "").replace(
		" ", ""
	)
	var guarded: String = (
		"if(district_size.x>0.0&&district_size.y>0.0){"
		+ "vec2site=(world+district_origin)/district_size;"
		+ "if(site.x>=0.0&&site.x<1.0&&site.y>=0.0&&site.y<1.0){"
		+ "vec4stone=texture(district,site);"
	)
	assert_true(source.contains(guarded), "先检查宽高，再按原图坐标限定四边的半开区间")


func test_pisa_east_and_istanbul_west() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.dir_exists(directory.path_join("maps/city")):
		pending("实景核对需要 NEWKOUKAI2_DATA 下的城市地图")
		return
	if DisplayServer.get_name() != "headless":
		_mirror_directories(_shader_cache, OS.get_user_data_dir().path_join("shader_cache"))
	for id: int in [9, 2]:
		var city: Hd2dCityGeometry = CityPortBuild.geometry(directory, id, ArtResolver.new())
		assert_not_null(city, "港 %d" % id)
		if city == null:
			continue
		var root: Node3D = city.build()
		var ground: MeshInstance3D = root.get_node("Ground")
		var material: ShaderMaterial = ground.material_override
		var district: Texture2D = material.get_shader_parameter(&"district")
		var extent: Vector2 = material.get_shader_parameter(&"district_size")
		assert_eq(extent, Vector2(city.map.width, city.map.height))
		var origin: Vector2 = material.get_shader_parameter(&"district_origin")
		assert_eq(origin, Vector2.ZERO)
		assert_not_null(district, "港 %d 有烘焙地坪" % id)
		if district != null and DisplayServer.get_name() != "headless":
			root.remove_child(ground)
			await _check_edge(ground, district.get_image(), extent, id == 9)
		root.free()


## 正交俯视，边界两侧各取一条外裙宽，沿岸覆盖整张图，每个像素中心对准烘焙图的一个纹素中心。
func _check_edge(ground: MeshInstance3D, plan: Image, extent: Vector2, east: bool) -> void:
	var label: String = "比萨东" if east else "伊斯坦布尔西"
	var width: int = roundi(Hd2dCityGround.APRON_M * plan.get_width() / extent.x)
	var view: SubViewport = SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(2 * width, plan.get_height())
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(view)
	view.add_child(ground)
	var camera: Camera3D = Camera3D.new()
	camera.set_orthogonal(extent.y, 0.1, 100.0)
	camera.position = Vector3(extent.x if east else 0.0, 10.0, extent.y * 0.5)
	camera.rotation.x = -PI * 0.5
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	view.add_child(camera)
	await RenderingServer.frame_post_draw
	var baked: Image = view.get_texture().get_image()
	var material: ShaderMaterial = ground.material_override
	material.set_shader_parameter(&"district_size", Vector2.ZERO)
	await RenderingServer.frame_post_draw
	var base: Image = view.get_texture().get_image()
	var apron: Rect2i = Rect2i(width if east else 0, 0, width, view.size.y)
	assert_true(
		baked.get_region(apron).get_data() == base.get_region(apron).get_data(),
		label + "外裙逐像素等于关闭烘焙的程序地面"
	)
	var inside: int = width - 1 if east else width
	var edge: int = plan.get_width() - 1 if east else 0
	var changed: int = 0
	var opaque: int = 0
	var mismatch: int = 0
	for y: int in view.size.y:
		var expected: Color = plan.get_pixel(edge, y)
		if expected.a < 0.99:
			continue
		opaque += 1
		var sample: Color = baked.get_pixel(inside, y)
		if sample != base.get_pixel(inside, y):
			changed += 1
		var delta: Color = sample - expected
		if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 0.03:
			mismatch += 1
	gut.p(
		"%s外裙 %d 像素，贴边不透明 %d，生效 %d，色差超限 %d" % [label, apron.get_area(), opaque, changed, mismatch]
	)
	assert_gt(changed, 0, label + "内侧仍显示烘焙地坪")
	assert_eq(mismatch, 0, label + "贴边不透明纹素保持原色")


func _mirror_directories(source: String, target: String) -> void:
	if source == target or not DirAccess.dir_exists_absolute(source):
		return
	DirAccess.make_dir_recursive_absolute(target)
	for child: String in DirAccess.get_directories_at(source):
		_mirror_directories(source.path_join(child), target.path_join(child))
