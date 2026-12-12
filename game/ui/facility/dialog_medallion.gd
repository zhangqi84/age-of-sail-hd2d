# RC-165（用户 11-02 选方案 B，规格 docs/art/ui-hd2d.md §6.1.1）：对白框左上的说话人像章，只放当前说话人的
# face_156。设施对白框与设施外文字框共用：画布、头像圆、名牌都按对白框左上 (dx, dy) 的相对坐标摆。
# 绘制顺序 medal_back → 头像（medal_mask 裁圆） → medal；名牌、名字由宿主画在像章之下。
# 说话人没有 face_156 时整枚收起（不再从立绘裁），宿主把名牌与正文退回原位。
class_name DialogMedallion
extends Control

## 1920 基准、相对对话框左上：像章画布、头像圆、带像章时的名牌矩形。
const CANVAS: Rect2 = Rect2(8, -96, 204, 204)
const FACE: Rect2 = Rect2(35, -69, 150, 150)
const PLATE: Rect2 = Rect2(150, -40, 280, 52)
## 名字在 x = dx + 200 到 dx + 430 之间居中：名牌左端 50 藏在像章后面。
const PLATE_HIDDEN: float = 50.0
## 带像章时正文左边。
const TEXT_LEFT: float = 228.0
## 像章伸出对白框上沿的高度（框被移到画面上方时给它留位）。
const OVERHANG: float = 96.0
## 换说话人时头像淡入。
const FADE: float = 0.12

var back: TextureRect
var mask: TextureRect
var face: TextureRect
var ring: TextureRect
var _fade: Tween


func _init() -> void:
	name = "DialogMedallion"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	back = _rect("MedalBack")
	add_child(back)
	mask = _rect("MedalMask")
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(mask)
	face = _rect("Face")
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mask.add_child(face)
	ring = _rect("Medal")
	add_child(ring)
	hide()


static func _rect(node_name: String) -> TextureRect:
	var result: TextureRect = TextureRect.new()
	result.name = node_name
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_SCALE
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


## 说话人立绘 ID → face_156（<ID>:face）；没登记就是没有，返回 null。
static func face_for(art: ArtResolver, portrait: StringName) -> Texture2D:
	if art == null or portrait.is_empty():
		return null
	var key: StringName = StringName(String(portrait) + ":face")
	if art.asset_path(key, &"shared").is_empty():
		return null
	return art.resolve(key, &"shared") as Texture2D


## 三张切图：medal_back、medal、medal_mask。
func set_art(art: ArtResolver) -> void:
	back.texture = _part(art, &"ui:hd2d.portrait.medal_back")
	ring.texture = _part(art, &"ui:hd2d.portrait.medal")
	mask.texture = _part(art, &"ui:hd2d.portrait.medal_mask")


static func _part(art: ArtResolver, key: StringName) -> Texture2D:
	if art == null or art.asset_path(key, &"shared").is_empty():
		return null
	return art.resolve(key, &"shared") as Texture2D


## texture 为空时收起整枚像章；换了人就让头像淡入。
func show_face(texture: Texture2D) -> void:
	var changed: bool = texture != face.texture
	face.texture = texture
	visible = texture != null and mask.texture != null
	if changed and visible and is_inside_tree():
		if _fade != null:
			_fade.kill()
		face.modulate.a = 0.0
		_fade = create_tween()
		_fade.tween_property(face, ^"modulate:a", 1.0, FADE)
	elif not visible:
		face.modulate.a = 1.0


## origin：对话框左上角（像素）；k：1920 基准换算到当前像素的倍率。
func place(origin: Vector2, k: float) -> void:
	position = origin + CANVAS.position * k
	size = CANVAS.size * k
	for part: TextureRect in [back, ring]:
		part.position = Vector2.ZERO
		part.size = size
	mask.position = (FACE.position - CANVAS.position) * k
	mask.size = FACE.size * k
	face.position = Vector2.ZERO
	face.size = mask.size


## 带像章时名牌的矩形（像素）。
static func plate_rect(origin: Vector2, k: float) -> Rect2:
	return Rect2(origin + PLATE.position * k, PLATE.size * k)
