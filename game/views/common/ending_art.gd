# 结局演出的美术小工具：推拉余量（manifest）、遮幅间取景（8:3 宽幅图与焦点区兜底）、中性占位图、
# 片尾 logo、字幕翻页三角。只读，不改状态。
class_name EndingArt
extends RefCounted

## 安全区缺省值与 content/art/shared/endings/manifest.json 的 safe_area 一致。
const DEFAULT_MARGIN: float = 0.06
const MAX_MARGIN: float = 0.1

## 宽幅构图（8:3，3840×1440）的文件名后缀：e1_climax → e1_climax_83（用户 11-15 同意美术批量出图）。
## 遮幅之间的可见区是 16:7（用户 11-15 定“细黑边”，上下各占屏高 1/9），宽幅图按高铺满、左右各裁约 7%。
const WIDE_SUFFIX: String = "_83"
## 没有登记焦点区的 16:9 图取画面上部 40%（人物头脸大多在这里），保证它完整落在可见区。
const DEFAULT_FOCUS: Rect2 = Rect2(0.0, 0.0, 1.0, 0.4)

static var _portrait: Texture2D
static var _picture: Texture2D


static func margin(art: ArtResolver) -> float:
	var manifest: Dictionary = _manifest(art)
	var safe: Variant = manifest.get("safe_area", {})
	if not safe is Dictionary:
		return DEFAULT_MARGIN
	var area: Dictionary = safe
	var value: Variant = area.get("push_pull_margin", DEFAULT_MARGIN)
	if not (value is float or value is int):
		return DEFAULT_MARGIN
	var number: float = value
	return clampf(number, 0.0, MAX_MARGIN)


## 结局插画：有宽幅版（id 加 _83，按发布包路径查）就用宽幅版，否则用原图；都没有返回 null。
## 选中的图把焦点区（宽幅版取整张）记在 meta "focus"，供 place 取景。
static func scene(
	art: ArtResolver, id: StringName, picture: TextureRect, allow_wide: bool = true
) -> Texture2D:
	if art == null or id.is_empty():
		return null
	var wide: StringName = StringName(String(id) + WIDE_SUFFIX)
	var texture: Texture2D = null
	# 满屏（无遮幅，如结-09“终”）用 16:9 原图；宽幅版铺满 16:9 会放大约 1.33 倍、裁掉四周。
	if allow_wide and not art.asset_path(wide, &"shared").is_empty():
		texture = art.resolve(wide, &"shared") as Texture2D
	# 宽幅图默认整张居中（可见区 16:7，左右各裁约 7%）；清单里给 <名>_83 登记 focus 可微调。
	picture.set_meta(
		&"focus", focus(art, wide, Rect2(0, 0, 1, 1)) if texture != null else focus(art, id)
	)
	if texture == null:
		texture = art.resolve(id, &"shared") as Texture2D
	return texture


## 焦点区（相对整张图 0–1）：结局插画清单里该图的 focus [x, y, w, h]，没登记取 DEFAULT_FOCUS。
static func focus(art: ArtResolver, id: StringName, fallback: Rect2 = DEFAULT_FOCUS) -> Rect2:
	var assets: Variant = _manifest(art).get("assets", {})
	if not assets is Dictionary:
		return fallback
	var table: Dictionary = assets
	var entry: Variant = table.get(String(id).trim_prefix("ending:"), {})
	if not entry is Dictionary:
		return fallback
	var fields: Dictionary = entry
	var raw: Variant = fields.get("focus", [])
	if not raw is Array:
		return fallback
	var values: Array = raw
	if values.size() != 4:
		return fallback
	var numbers: PackedFloat32Array = []
	for value: Variant in values:
		if not (value is float or value is int):
			return fallback
		var number: float = value
		numbers.append(number)
	var rect: Rect2 = Rect2(numbers[0], numbers[1], numbers[2], numbers[3])
	return rect.intersection(Rect2(0, 0, 1, 1))


## 遮幅之间的取景（插画区内坐标）：等比铺满插画区，焦点区尽量居中并完整落在区内；
## 焦点区比可见区还高时贴焦点区上沿（先保头顶），比可见区还宽时横向居中。
static func frame(texture_size: Vector2, band: Vector2, area: Rect2) -> Rect2:
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return Rect2(Vector2.ZERO, band)
	var scale: float = maxf(band.x / texture_size.x, band.y / texture_size.y)
	var shown: Vector2 = texture_size * scale
	var spot: Rect2 = Rect2(area.position * shown, area.size * shown)
	var offset: Vector2 = band * 0.5 - spot.get_center()
	# 焦点区比可见区还高时贴焦点区上沿（先保头顶）；横向一律以焦点区中心居中。
	if spot.size.y > band.y:
		offset.y = -spot.position.y
	for axis: int in 2:
		offset[axis] = clampf(offset[axis], band[axis] - shown[axis], 0.0)
	return Rect2(offset.round(), shown.round())


## 把插画按 frame 放进插画区；返回焦点区中心（插画区内坐标），作推拉的支点。
static func place(picture: TextureRect, band: Vector2) -> Vector2:
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	var area: Rect2 = picture.get_meta(&"focus", DEFAULT_FOCUS)
	var size: Vector2 = picture.texture.get_size() if picture.texture != null else band
	var rect: Rect2 = frame(size, band, area)
	picture.position = rect.position
	picture.size = rect.size
	var center: Vector2 = rect.position + area.get_center() * rect.size
	return center.clamp(Vector2.ZERO, band)


static func _manifest(art: ArtResolver) -> Dictionary:
	if art == null:
		return {}
	var path: String = art.art_directory.path_join("shared/endings/manifest.json")
	if not PackFiles.exists(path):
		return {}
	var raw: Variant = JSON.parse_string(PackFiles.read_text(path))
	if not raw is Dictionary:
		return {}
	var manifest: Dictionary = raw
	return manifest


## 片尾末帧的游戏 logo（按界面语言取简繁），未入库返回 null。
static func logo(art: ArtResolver) -> Texture2D:
	if art == null:
		return null
	var key: StringName = StringName("ui:hd2d.logo.title." + String(UiSkinHd.locale).to_lower())
	return art.resolve(key, &"shared") as Texture2D


## 中性占位：灰色半身剪影的径向渐变，不代表任何人物。
static func portrait_placeholder() -> Texture2D:
	if _portrait == null:
		var gradient: Gradient = Gradient.new()
		gradient.set_color(0, Color(0.55, 0.55, 0.58, 0.9))
		gradient.set_color(1, Color(0.55, 0.55, 0.58, 0.0))
		var texture: GradientTexture2D = GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.45)
		texture.fill_to = Vector2(0.5, 0.0)
		texture.width = 256
		texture.height = 256
		_portrait = texture
	return _portrait


## 中性占位：16:9 深色渐变，插画交付前使用。
static func picture_placeholder() -> Texture2D:
	if _picture == null:
		var gradient: Gradient = Gradient.new()
		gradient.set_color(0, Color(0.16, 0.18, 0.22))
		gradient.set_color(1, Color(0.05, 0.06, 0.08))
		var texture: GradientTexture2D = GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill_from = Vector2(0.5, 0.0)
		texture.fill_to = Vector2(0.5, 1.0)
		texture.width = 320
		texture.height = 180
		_picture = texture
	return _picture


## 字幕翻页三角：有切图 next_arrow.cream（#1352）用切图，否则引擎画一个奶油色下三角。
static func next_arrow(color: Color) -> Control:
	var arrow: Control = Control.new()
	arrow.name = "NextArrow"
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.hide()
	arrow.draw.connect(
		func() -> void:
			var area: Vector2 = arrow.size
			var slice: Variant = arrow.get_meta(&"slice") if arrow.has_meta(&"slice") else null
			if slice is Texture2D:
				var texture: Texture2D = slice
				arrow.draw_texture_rect(texture, Rect2(Vector2.ZERO, area), false)
				return
			arrow.draw_colored_polygon(
				PackedVector2Array(
					[Vector2.ZERO, Vector2(area.x, 0), Vector2(area.x * 0.5, area.y * 0.8)]
				),
				color
			)
	)
	return arrow


## 翻页三角换上切图（ui:hd2d.next_arrow.cream）；未入库时保持引擎画的三角。
static func dress_arrow(arrow: Control, art: ArtResolver) -> void:
	if art == null or arrow.has_meta(&"slice"):
		return
	if art.asset_path(&"ui:hd2d.next_arrow.cream", &"shared").is_empty():
		return
	arrow.set_meta(&"slice", art.resolve(&"ui:hd2d.next_arrow.cream", &"shared"))
	arrow.queue_redraw()
