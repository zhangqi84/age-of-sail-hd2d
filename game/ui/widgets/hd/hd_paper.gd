# 验收：无（A2 城市定稿帧；主导 2026-11-12 评审“子菜单外框比原型重”）
# A2 羊皮纸件按原型比例取图（原型拼图脚本 uikit.py）：纸面板 panel.s ×0.6、卷轴 panel.title_scroll ×0.64、
# 列表行底 list.row.* ×0.7，均以 1920 像素为准、再乘界面倍率 k。清单没写 basis 的切图经 UiSkin.box
# 会按界面倍率（1920 档 1.5）放大，边框与花饰比原型粗一倍多，所以这里按原图重新缩放并重设九宫边距。
class_name HdPaper
extends RefCounted

const PANEL: float = 0.6
const SCROLL: float = 0.64
const ROW: float = 0.7


## 纸面板（细边羊皮纸），content 为四边内边距（1920 像素）。
static func panel(art: ArtResolver, k: float, content: Vector2) -> StyleBoxTexture:
	var style: StyleBoxTexture = nine(art, "panel.s", PANEL, k)
	style.content_margin_left = content.x * k
	style.content_margin_right = content.x * k
	style.content_margin_top = content.y * k
	style.content_margin_bottom = content.y * k
	return style


## 卷轴标题底，左右留 side（1920 像素）给卷轴两端。
static func scroll(art: ArtResolver, k: float, side: float = 96.0) -> StyleBoxTexture:
	var style: StyleBoxTexture = nine(art, "panel.title_scroll", SCROLL, k)
	style.content_margin_left = side * k
	style.content_margin_right = side * k
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


## 列表行底（list.row.hover / list.row.selected），左让 lead（1920 像素）。
static func row(art: ArtResolver, key: String, k: float, lead: float) -> StyleBoxTexture:
	var style: StyleBoxTexture = nine(art, key, ROW, k)
	style.content_margin_left = lead * k
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


## 按 scale × k 重新缩放九宫切图（线性重采样，缩小时不起锯齿）。
static func nine(art: ArtResolver, key: String, scale: float, k: float) -> StyleBoxTexture:
	var style: StyleBoxTexture = UiSkin.box(art, StringName("hd2d." + key))
	var raw: Variant = style.get_meta(UiSkin.SOURCE_TEXTURE_META, null)
	var source: Texture2D = raw if raw is Texture2D else null
	var margins: PackedFloat64Array = style.get_meta(
		UiSkin.SOURCE_MARGINS_META, PackedFloat64Array()
	)
	if source == null:
		return style
	var ratio: float = scale * k
	style.texture = UiSkin._scaled_texture(source, ratio, true)
	if margins.size() == 4:
		for side: int in 4:
			style.set_texture_margin(side, roundi(margins[side] * ratio))
	style.set_expand_margin_all(0)
	return style
