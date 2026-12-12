# RC-165 追加（用户 11-02 认可像章时提）：设施外的 HD 文字框（港内、海上）按本页行数收高度，贴着原来的下沿；
# 左侧有 HUD 栏（海上状态与命令栏）时框从栏右侧开始，不再压住它。只改版式，不改打字与确认时序。
class_name TextBoxFit
extends RefCounted

## 至少留两行：一行字的框和两行字的一样高，不随句子长短跳动。
const MIN_ROWS: int = 2
## 与左侧 HUD 栏之间的空隙（设计单位）。
const GAP: float = 8.0


## 本页（打字前就已知的整页文字）要占的行数：换行与 NEWLINE 控制各起一行，长行按正文宽度折行；
## CLEAR 分几屏时取最多的一屏。有 POSITION（按行列定位）时算不准，返回 -1，由调用方保留原高度。
static func rows(text: FormattedText, font: Font, font_size: int, width: float) -> int:
	if text == null:
		return MIN_ROWS
	var lines: Array[String] = [""]
	var most: int = 0
	var next_control: int = 0
	for index: int in text.text.length() + 1:
		while next_control < text.controls.size() and text.controls[next_control].at <= index:
			var control: TextControl = text.controls[next_control]
			next_control += 1
			match control.kind:
				TextControl.Kind.NEWLINE:
					lines.append("")
				TextControl.Kind.CLEAR:
					most = maxi(most, _wrapped(lines, font, font_size, width))
					lines = [""]
				TextControl.Kind.POSITION:
					return -1
		if index < text.text.length():
			var character: String = text.text[index]
			if character == "\n":
				lines.append("")
			else:
				lines[-1] += character
	return maxi(MIN_ROWS, maxi(most, _wrapped(lines, font, font_size, width)))


static func _wrapped(lines: Array[String], font: Font, font_size: int, width: float) -> int:
	var total: int = 0
	for line: String in lines:
		var advance: float = (
			font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			if font != null
			else 0.0
		)
		total += maxi(1, ceili(advance / maxf(1.0, width) - 0.001))
	return total


## 左侧 HUD 栏要让出的横向位置（像素）：与框竖向重叠、且是左侧窄栏（左缘在画面左四分之一内、右缘不过半屏）
## 的占用区，取最右的右缘。右缘过半屏的不是侧栏，不让（RC-056：命令列占用区算错时曾把框推到屏幕右外）。
static func left_edge(
	reserved: Array[Rect2], viewport: Vector2, top: float, bottom: float
) -> float:
	var edge: float = 0.0
	for rect: Rect2 in reserved:
		if (
			rect.position.x < viewport.x * 0.25
			and rect.end.x <= viewport.x * 0.5
			and rect.end.y > top
			and rect.position.y < bottom
		):
			edge = maxf(edge, rect.end.x + UiScale.px(GAP))
	return edge
