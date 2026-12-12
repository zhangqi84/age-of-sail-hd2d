# hd2d.md §5 精灵规格：朝向镜头的公告板，最近邻过滤，alpha scissor，底边中心锚点。
# 现代精灵 64 像素/米；回退的原版精灵（32 像素帧）按 16 像素/米，同样占 2 米。
class_name Hd2dBillboard
extends Sprite3D

const MODERN_PIXELS_PER_METER: float = 64.0
const CLASSIC_PIXELS_PER_METER: float = 16.0
## 选 hash 时边缘更柔，但移动端代价未承诺（T13）；默认 scissor。
var alpha_hash: bool = false


func _init() -> void:
	billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	shaded = true
	double_sided = true
	centered = false
	set_pixels_per_meter(MODERN_PIXELS_PER_METER)
	_apply_alpha()


func set_pixels_per_meter(value: float) -> void:
	pixel_size = 1.0 / maxf(1.0, value)


func set_alpha_hash(value: bool) -> void:
	alpha_hash = value
	_apply_alpha()


## 换贴图并把锚点放到底边中心：节点位置就是脚底着地点。
## baseline_px 为鞋底着地行的下沿（像素，自画布顶起算，不含）；省略时取画布底边。
func show_texture(value: Texture2D, baseline_px: float = -1.0) -> void:
	texture = value
	if value != null:
		var bottom: float = value.get_height() if baseline_px < 0.0 else baseline_px
		offset = Vector2(-value.get_width() * 0.5, -(value.get_height() - bottom))


func _apply_alpha() -> void:
	alpha_cut = SpriteBase3D.ALPHA_CUT_HASH if alpha_hash else SpriteBase3D.ALPHA_CUT_DISCARD
