# #122 中文292860起五表；直接使用K03归一后的RGB6，不重新反转索引。
class_name CityPaletteMaterial
extends RefCounted


static func make(resolver: ArtResolver, selection: Vector2i) -> ShaderMaterial:
	var raw: Variant = resolver.read_verified_json("maps/palettes.json")
	if not raw is Array:
		return null
	var tables: Array = raw
	if selection.x < 0 or selection.x >= tables.size():
		return null
	var row: Dictionary = tables[selection.x]
	var variants: Array = row["MOD01_normalized_RGB6_by_invert"]
	var colors: Array = variants[selection.y]
	var image: Image = Image.create(16, 1, false, Image.FORMAT_RGBA8)
	for index: int in 16:
		var rgb: Array = colors[index]
		var channels: Array[int] = []
		for channel: int in 3:
			var value: int = rgb[channel]
			channels.append((value << 2) | (value >> 4))
		image.set_pixel(index, 0, Color8(channels[0], channels[1], channels[2]))
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = preload("res://game/render/city_palette.gdshader")
	material.set_shader_parameter("palette_texture", ImageTexture.create_from_image(image))
	return material
