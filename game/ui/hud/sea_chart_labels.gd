# 海图港名纸牌的尺寸（C3：自绘文字量宽用例与绘制共用同一算法）。
# 纸牌按港名宽度加左右内边距生成，字号随海图缩放（SeaChartView._font：SECONDARY_SIZE × 1.5 × 缩放）。
class_name SeaChartLabels
extends RefCounted


## 港名 text 在海图缩放 scale 下的纸牌尺寸（像素）。
static func box(text: String, scale: float) -> Vector2:
	var font: Font = UiSkinHd.font(true)
	var font_size: int = ceili(UiSkinHd.SECONDARY_SIZE * 1.5 * scale)
	var pad: Vector2 = SeaChartView.LABEL_PAD * scale
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size) + pad * 2.0
