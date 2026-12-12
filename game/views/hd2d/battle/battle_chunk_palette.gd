# 海战地形调色：区块资源里各张参数贴图在战场所在世界格的颜色（从 BattleTerrain 拆出，供后台计算用，不载入资源）。
class_name BattleChunkPalette
extends RefCounted

const PALETTE_KEYS: Array[String] = [
	"pw_open",
	"pw_deep",
	"pw_shore",
	"pw_lagoon",
	"pw_misc",
	"pw_river",
	"biome",
	"pg_tint",
	"pg_a",
	"pg_b",
	"pg_sand",
	"pg_ice_a",
	"pg_ice_b",
	"pg_rock",
	"pg_mode"
]


## 区块在世界格 world_cell 处的地貌参数：每张参数贴图取那一点的颜色，做成 1×1 贴图图像。
## 读不到时为空表（着色器用默认值）。
static func sample(resource: Resource, world_cell: Vector2i) -> Dictionary:
	var result: Dictionary = {}
	if resource == null:
		return result
	var data: Dictionary = resource.get_meta("chunk", {})
	var textures: Dictionary = data.get("tex", {})
	var rect: Rect2i = data.get("rect", Rect2i())
	if rect.size.x <= 0 or rect.size.y <= 0:
		return result
	var local: Vector2 = Vector2(world_cell) + Vector2(0.5, 0.5) - Vector2(rect.position)
	var uv: Vector2 = (local / Vector2(rect.size)).clamp(Vector2.ZERO, Vector2.ONE)
	for key: String in PALETTE_KEYS:
		var raw: Variant = textures.get(key)
		if not raw is PackedByteArray:
			continue
		var bytes: PackedByteArray = raw
		var image: Image = Image.new()
		if image.load_png_from_buffer(bytes) != OK:
			continue
		var pixel: Vector2i = Vector2i(
			clampi(int(uv.x * image.get_width()), 0, image.get_width() - 1),
			clampi(int(uv.y * image.get_height()), 0, image.get_height() - 1)
		)
		var color: Color = image.get_pixelv(pixel)
		var single: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		single.set_pixel(0, 0, color)
		result[key] = single
	return result
