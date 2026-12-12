# #122 CH DAA7/DAE9、B10C：k对应M(2k)，16x16图块，运行时构建不保存派生资源。
class_name CityTileSetBuilder
extends RefCounted
var _cache: Dictionary = {}


func build(identifier: int, texture: Texture2D) -> TileSet:
	if texture == null:
		return null
	var key: String = "%d:%d" % [identifier, texture.get_instance_id()]
	if _cache.has(key):
		return _cache[key]
	var atlas: TileSetAtlasSource = TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = Vector2i(16, 16)
	for y: int in texture.get_height() / 16:
		for x: int in texture.get_width() / 16:
			atlas.create_tile(Vector2i(x, y))
	var result: TileSet = TileSet.new()
	result.tile_size = Vector2i(16, 16)
	result.add_source(atlas, 0)
	_cache[key] = result
	return result
