# 验收：ACC-M13-PRESENT。实机离屏对比同一时间的水面片元。纯无头 Dummy 不执行着色器。
extends SceneTree

const WATER: Shader = preload("res://game/views/hd2d/sea/runtime/hd2d_sea_water.gdshader")
const EDGE: int = 512
var viewport := SubViewport.new()
var paint := ShaderMaterial.new()
var errors: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _texture(color: Color) -> ImageTexture:
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _run() -> void:
	viewport.size = Vector2i(EDGE, EDGE)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 16
	camera.position = Vector3(8, 20, 8)
	camera.rotation.x = -PI * .5
	var sun := DirectionalLight3D.new()
	viewport.add_child(sun)
	sun.rotation.x = -1.
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 16
	var surface := MeshInstance3D.new()
	surface.mesh = plane
	surface.position = Vector3(8, 0, 8)
	viewport.add_child(surface)
	surface.material_override = paint
	paint.shader = WATER
	paint.set_shader_parameter("region_size", Vector2(16, 16))
	for key: String in ["pw_open", "pw_deep", "pw_river", "pw_shore", "pw_lagoon", "pw_misc"]:
		paint.set_shader_parameter(key, _texture(Color(.15, .43, .68, .3)))
	paint.set_shader_parameter("normal_tex", _texture(Color(.5, .5, 1)))
	paint.set_shader_parameter("current_dir", Vector2(-1, 1).normalized())
	paint.set_shader_parameter("wave_time", 4.25)
	paint.set_shader_parameter("ship_pos", Vector2(9, 8))
	paint.set_shader_parameter("ship_speed", .9)
	paint.set_shader_parameter("trail_n", 3)
	var trail: Array[Vector4] = [
		Vector4(9, 8, 0, .9), Vector4(7, 8, .42, .9), Vector4(5, 8, .85, .9)
	]
	trail.resize(16)
	paint.set_shader_parameter("trail", trail)
	for tier: int in 3:
		paint.set_shader_parameter("detail", tier)
		for test: Vector2 in [
			Vector2.ZERO, Vector2(.36, 0), Vector2(6, 1), Vector2(6, 0), Vector2(.49, 0)
		]:
			paint.set_shader_parameter("depth_tex", _texture(Color(test.x / 6., 0, 0)))
			paint.set_shader_parameter("river_tex", _texture(Color(test.y, .5, 0)))
			paint.set_shader_parameter("river_on", test.y > 0)
			paint.set_shader_parameter("storm", 1. if test.x < 1. else 0.)
			var base: Image = await _sample(0)
			var active: Image = await _sample(7)
			var same: bool = base.get_data() == active.get_data()
			var masked: bool = test.y == 1 or test.x < (.55 if tier == 0 else .4)
			print("档位 ", tier, " 岸距 / 河道 ", test, " 零增量 ", same)
			if same != masked:
				errors += 1
	# 保持同一函数与像素坐标，仅将输出改成 0.35 阈值掩码，统计无岸无船样区。
	var mask := Shader.new()
	var source: String = WATER.code.replace(
		"shader_type spatial;", "shader_type spatial;\nrender_mode unshaded;"
	)
	source = source.replace(
		'#include "hd2d_sea_lamps.gdshaderinc"',
		'#include "res://game/views/hd2d/sea/runtime/hd2d_sea_lamps.gdshaderinc"'
	)
	mask.code = (
		source.left(source.rfind("}"))
		+ """
	ALBEDO = vec3(step(.35, current_crest(q, fleck).z));
	EMISSION = vec3(0.);
}
"""
	)
	paint.shader = mask
	paint.set_shader_parameter("detail", 2)
	paint.set_shader_parameter("current_dir", Vector2(-1, 1).normalized())
	paint.set_shader_parameter("depth_tex", _texture(Color.WHITE))
	paint.set_shader_parameter("storm", 0.)
	paint.set_shader_parameter("trail_n", 0)
	var previous: int = 0
	for level: int in range(1, 8):
		var frame: Image = await _sample(level)
		frame.convert(Image.FORMAT_L8)
		var covered: int = 0
		for value: int in frame.get_data():
			if value > 128:
				covered += 1
		print("流力 ", level, " 外海白沫 %.2f%%" % (100. * covered / (EDGE * EDGE)))
		if covered <= previous:
			errors += 1
		previous = covered
	print("洋流实测异常数 ", errors)
	quit(1 if errors else 0)


func _sample(level: int) -> Image:
	paint.set_shader_parameter("current_strength", level / 7.)
	paint.set_shader_parameter(
		"current_shape",
		Vector4(
			Hd2dSeaSurface.SPACING[level],
			Hd2dSeaSurface.SPEED[level],
			Hd2dSeaSurface.SLOPE[level],
			Hd2dSeaSurface.FOAM[level]
		)
	)
	for i: int in 3:
		await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()
