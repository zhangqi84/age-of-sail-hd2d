# 造船厂船图（用户 11-16 选定 C 墨线稿）：先取线稿 original:ship_type:<船型>:lineart（美术 11-16 定名，
# 文件 shared/ship_cards/lineart/<船型>.png），未入库时退回彩图
# original:ship_type:<船型>:card。线稿是透明底墨线，批量版已画满画布、墨色够深（美术 11-16），原样显示；
# 放大与压墨两个参数留着，实拍嫌淡时压墨最多到 0.9，再深由美术从源头调。
class_name ShipArt
extends RefCounted

## 线稿相对彩图的放大倍数。
const LINEART_SCALE: float = 1.0
## 墨线压深（1 为不压）。
const LINEART_INK: Color = Color.WHITE
const META: StringName = &"ship_lineart"
const SMALL_META: StringName = &"ship_lineart_small"
## 船-03（用户 11-18 选 A）：羊皮纸面板上的线稿改印深褐墨（#3b2414），不再是纯黑。
const INK_SHADER: Shader = preload("res://game/ui/facility/ship_ink.gdshader")

## 测试与截图夹具用：船型 → 线稿贴图，优先于美术索引。
static var overrides: Dictionary[int, Texture2D] = {}
## 同上，小尺寸线稿。
static var small_overrides: Dictionary[int, Texture2D] = {}


## 船型的船图；线稿贴图带 META 标记。
static func picture(art: ArtResolver, type_id: int) -> Texture2D:
	if type_id < 0 or art == null:
		return null
	var lineart: Texture2D = overrides.get(type_id, null)
	var key: StringName = StringName("original:ship_type:%d:lineart" % type_id)
	if lineart == null and FacilityView.indexed(art, key):
		lineart = art.resolve(key, &"shared") as Texture2D
	if lineart != null:
		lineart.set_meta(META, true)
		return lineart
	var card: StringName = StringName("original:ship_type:%d:card" % type_id)
	if FacilityView.indexed(art, card):
		return art.resolve(card, &"shared") as Texture2D
	return null


## 列表小图（⑩ 人事一屏等）：先取小尺寸专用线稿 original:ship_type:<船型>:lineart_small
## （用户 11-19 要美术重画一套小尺寸线稿；文件 shared/ship_cards/lineart_small/<船型>.png，12 月入库），
## 未入库时退回 picture()（大线稿，由列表用缩小着色器显示）。按索引键判断，不看文件是否存在。
static func thumbnail(art: ArtResolver, type_id: int) -> Texture2D:
	if type_id < 0 or art == null:
		return null
	var small: Texture2D = small_overrides.get(type_id, null)
	var key: StringName = StringName("original:ship_type:%d:lineart_small" % type_id)
	if small == null and FacilityView.indexed(art, key):
		small = art.resolve(key, &"shared") as Texture2D
	if small != null:
		small.set_meta(SMALL_META, true)
		return small
	return picture(art, type_id)


static func is_small(texture: Texture2D) -> bool:
	return texture != null and texture.get_meta(SMALL_META, false) == true


## 线稿重着色为深褐墨的材质（每次新建，各处互不影响）。
static func ink_material() -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = INK_SHADER
	return material


static func is_lineart(texture: Texture2D) -> bool:
	return texture != null and texture.get_meta(META, false) == true


## 把显示船图的 TextureRect 按线稿放大、压墨；彩图不动。base 为彩图时的尺寸。
static func fit(rect: TextureRect, base: Vector2) -> void:
	var lineart: bool = is_lineart(rect.texture)
	rect.custom_minimum_size = base * (LINEART_SCALE if lineart else 1.0)
	rect.self_modulate = LINEART_INK if lineart else Color.WHITE
