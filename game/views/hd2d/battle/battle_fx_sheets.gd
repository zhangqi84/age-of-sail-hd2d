# hd2d-battle.md §4.2 海战特效的程序占位：美术 B1 的 hd2d:fx:{key} 序列帧未入库时，按同一规格（帧宽高、帧数、横排）
# 现画一张序列帧，播放器走同一条路径。只用固定种子的画面散列，不碰规则随机流。每个键只画一次并缓存。
class_name BattleFxSheets
extends RefCounted

## 键 → [帧宽, 帧高, 帧数]（与需求文档第 4.2 节一致）。
const SPECS: Dictionary = {
	"muzzle_flash": [64, 64, 4],
	"cannon_smoke": [128, 128, 8],
	"cannonball": [16, 16, 2],
	"splash": [64, 128, 6],
	"hit_debris": [64, 64, 6],
	"damage_smoke": [64, 128, 8],
	"fire": [64, 96, 6],
	"sink": [256, 128, 8],
	"boarding": [128, 128, 6],
}
const OUTLINE: Color = Color("422815")

static var _cache: Dictionary = {}
static var _lock: Mutex = Mutex.new()


## 键的程序序列帧；未知键为 null。
static func sheet(key: String) -> Texture2D:
	_lock.lock()
	var result: Texture2D = _cache.get(key)
	if result == null and SPECS.has(key):
		var spec: Array = SPECS[key]
		var width: int = spec[0]
		var height: int = spec[1]
		var frames: int = spec[2]
		var image: Image = _draw(key, width, height, frames)
		result = ImageTexture.create_from_image(image)
		_cache[key] = result
	_lock.unlock()
	return result


static func _draw(key: String, width: int, height: int, frames: int) -> Image:
	var image: Image = Image.create_empty(width * frames, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(key)
	for frame: int in frames:
		var t: float = float(frame) / maxf(1.0, frames - 1.0)
		var origin: Vector2 = Vector2(frame * width, 0)
		match key:
			"muzzle_flash":
				_blob(
					image,
					origin + Vector2(width * 0.5, height * 0.5),
					(0.22 + 0.2 * t) * width,
					Color(1.0, 0.95, 0.7).lerp(Color(1.0, 0.55, 0.15), t),
					1.0 - t * 0.7
				)
				_blob(
					image,
					origin + Vector2(width * 0.5, height * 0.5),
					(0.1 + 0.05 * t) * width,
					Color(1, 1, 0.95),
					1.0 - t
				)
			"cannon_smoke":
				for puff: int in 6:
					var angle: float = rng.randf() * TAU
					var spread: float = (0.08 + 0.25 * t) * width * rng.randf_range(0.5, 1.0)
					var center: Vector2 = (
						origin
						+ Vector2(width, height) * 0.5
						+ Vector2(cos(angle), sin(angle) * 0.6) * spread
					)
					center.y -= t * height * 0.15
					_blob(
						image,
						center,
						(0.12 + 0.14 * t) * width,
						Color(0.86, 0.84, 0.8),
						0.85 * (1.0 - t)
					)
			"cannonball":
				var center: Vector2 = origin + Vector2(width, height) * 0.5
				_blob(image, center, width * 0.32, Color(0.12, 0.11, 0.1), 1.0, true)
				_blob(
					image,
					center + Vector2(-2, -2),
					width * 0.12,
					Color(0.6, 0.6, 0.6),
					0.8 - t * 0.3
				)
			"splash":
				var rise: float = sin(t * PI)
				for drop: int in 14:
					var x: float = width * 0.5 + rng.randf_range(-0.28, 0.28) * width * (0.5 + t)
					var y: float = height - 6.0 - rise * height * rng.randf_range(0.45, 0.9)
					_blob(
						image,
						origin + Vector2(x, y),
						rng.randf_range(3.0, 7.0),
						Color(0.92, 0.97, 1.0),
						0.95 - t * 0.5
					)
				_blob(
					image,
					origin + Vector2(width * 0.5, height - 6.0),
					width * (0.18 + 0.2 * t),
					Color(0.85, 0.94, 1.0),
					0.7 * (1.0 - t)
				)
			"hit_debris":
				for chip: int in 12:
					var angle: float = rng.randf_range(-PI, 0.0)
					var reach: float = (0.1 + 0.4 * t) * width * rng.randf_range(0.6, 1.0)
					var center: Vector2 = (
						origin
						+ Vector2(width * 0.5, height * 0.6)
						+ Vector2(cos(angle), sin(angle)) * reach
					)
					center.y += t * t * height * 0.35
					_rect(
						image,
						center,
						Vector2(rng.randf_range(2, 5), rng.randf_range(1, 3)),
						Color(0.45, 0.3, 0.16),
						1.0 - t * 0.6
					)
				_blob(
					image,
					origin + Vector2(width * 0.5, height * 0.55),
					width * 0.18 * (1.0 - t),
					Color(1.0, 0.8, 0.4),
					0.8 * (1.0 - t)
				)
			"damage_smoke":
				for puff: int in 5:
					var phase: float = fmod(t + puff / 5.0, 1.0)
					var center: Vector2 = (
						origin
						+ Vector2(
							width * (0.5 + 0.12 * sin(phase * 5.0 + puff)),
							height * (0.9 - 0.75 * phase)
						)
					)
					_blob(
						image,
						center,
						width * (0.12 + 0.16 * phase),
						Color(0.18, 0.17, 0.17),
						0.8 * (1.0 - phase)
					)
			"fire":
				for flame: int in 7:
					var phase: float = fmod(t + flame / 7.0, 1.0)
					var x: float = width * (0.5 + 0.22 * sin(flame * 2.3 + t * 6.0))
					var center: Vector2 = origin + Vector2(x, height * (0.88 - 0.6 * phase))
					var color: Color = Color(1.0, 0.85, 0.35).lerp(Color(0.85, 0.2, 0.05), phase)
					_blob(image, center, width * (0.2 - 0.12 * phase), color, 1.0 - phase * 0.8)
			"sink":
				var center: Vector2 = origin + Vector2(width, height) * 0.5
				for ring: int in 3:
					var radius: float = (0.12 + 0.12 * ring + 0.18 * t) * width
					_ring(
						image, center, radius, radius * 0.38, Color(0.9, 0.96, 1.0), 0.8 * (1.0 - t)
					)
				for bubble: int in 10:
					var b: Vector2 = (
						center
						+ Vector2(
							rng.randf_range(-0.3, 0.3) * width, rng.randf_range(-0.2, 0.2) * height
						)
					)
					_blob(
						image, b, rng.randf_range(2.0, 5.0), Color(0.95, 0.98, 1.0), 0.9 - t * 0.6
					)
			"boarding":
				for puff: int in 6:
					var angle: float = rng.randf() * TAU
					var center: Vector2 = (
						origin
						+ Vector2(width, height) * 0.5
						+ Vector2(cos(angle), sin(angle) * 0.5) * width * (0.1 + 0.22 * t)
					)
					_blob(
						image,
						center,
						width * (0.1 + 0.08 * t),
						Color(0.78, 0.7, 0.58),
						0.75 * (1.0 - t * 0.7)
					)
				if frame % 2 == 0:
					var a: Vector2 = (
						origin
						+ Vector2(
							width * rng.randf_range(0.25, 0.5), height * rng.randf_range(0.3, 0.5)
						)
					)
					_slash(image, a, a + Vector2(width * 0.3, height * 0.2), Color(1, 1, 0.92))
	return image


static func _blob(
	image: Image, center: Vector2, radius: float, color: Color, alpha: float, outline: bool = false
) -> void:
	if radius <= 0.5 or alpha <= 0.0:
		return
	var r: int = ceili(radius) + 1
	for y: int in range(int(center.y) - r, int(center.y) + r + 1):
		for x: int in range(int(center.x) - r, int(center.x) + r + 1):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			var d: float = Vector2(x + 0.5, y + 0.5).distance_to(center) / radius
			if d > 1.0:
				continue
			var paint: Color = OUTLINE if outline and d > 0.82 else color
			var a: float = alpha * (1.0 if outline else clampf((1.0 - d) * 2.2, 0.0, 1.0))
			_put(image, x, y, Color(paint, a))


static func _ring(
	image: Image, center: Vector2, rx: float, ry: float, color: Color, alpha: float
) -> void:
	for step: int in 96:
		var angle: float = step * TAU / 96.0
		var point: Vector2 = center + Vector2(cos(angle) * rx, sin(angle) * ry)
		_put(image, int(point.x), int(point.y), Color(color, alpha))


static func _rect(image: Image, center: Vector2, size: Vector2, color: Color, alpha: float) -> void:
	for y: int in range(int(center.y - size.y * 0.5), int(center.y + size.y * 0.5) + 1):
		for x: int in range(int(center.x - size.x * 0.5), int(center.x + size.x * 0.5) + 1):
			_put(image, x, y, Color(color, alpha))


static func _slash(image: Image, from: Vector2, to: Vector2, color: Color) -> void:
	for step: int in 24:
		var point: Vector2 = from.lerp(to, step / 23.0)
		_put(image, int(point.x), int(point.y), Color(color, 0.95))
		_put(image, int(point.x), int(point.y) + 1, Color(color, 0.5))


static func _put(image: Image, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
		return
	var below: Color = image.get_pixel(x, y)
	var a: float = color.a + below.a * (1.0 - color.a)
	if a <= 0.0:
		return
	var rgb: Color = (
		(
			Color(color.r, color.g, color.b) * color.a
			+ Color(below.r, below.g, below.b) * below.a * (1.0 - color.a)
		)
		/ a
	)
	image.set_pixel(x, y, Color(rgb.r, rgb.g, rgb.b, a))
