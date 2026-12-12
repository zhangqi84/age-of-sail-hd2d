# A0 界面规范（用户 2026-11-10 选 A）：统一的文字溢出、换行与字号下限（规划 C3）。
# 以前各处在七种规则里各挑一种（local/line4-review/控件盘点.md 第 12 节），这里收成四种策略：
#   CLIP      裁掉放不下的部分，悬停给完整提示（只用于名字一类可裁的短文）
#   ELLIPSIS  结尾省略号，悬停给完整提示
#   SHRINK    先按比例缩字号，到下限仍放不下再加省略号
#   WRAP      按词折行（说明、问句）；先定宽度再设文字，避免定尺寸前折出错行数
# 禁止“只裁不加省略号”（会无声丢字）。字号按 1920 设计值给，1280×720 下不小于 16 像素。
class_name TextFit
extends RefCounted

enum Mode { CLIP, ELLIPSIS, SHRINK, WRAP }

## 1280×720 下最小 16 像素（A0 硬约束），换算成 1920 设计值是 24。
const MIN_DESIGN_SIZE: int = 24
## SHRINK 默认缩到原字号的 0.75 为止。
const SHRINK_FLOOR: float = 0.75
## 屏上最小字号（像素）。
const MIN_PIXELS: float = 16.0
const _BASE_META: StringName = &"text_fit_base_size"
const _MODE_META: StringName = &"text_fit_mode"
const _FLOOR_META: StringName = &"text_fit_floor"
const _WATCH_META: StringName = &"text_fit_watch"
## 按钮上由本类挂的完整提示；和现提示不一致就是别处设的（如禁用原因），不动它。
const _TIP_META: StringName = &"text_fit_tip"


## 设计字号（1920）乘以界面倍率 k；正文类字号不低于 MIN_DESIGN_SIZE，标题等大字照给定值。
static func font_size(design: int, k: float) -> int:
	return ceili(maxi(design, MIN_DESIGN_SIZE) * k)


## SHRINK 的下限比例：默认 0.75，但缩完不低于 16 像素。
static func shrink_floor(size: int) -> float:
	return clampf(MIN_PIXELS / maxf(size, 1.0), SHRINK_FLOOR, 1.0)


## 宽度统一取 clamp(内容宽 + 两侧内边距, 最小宽, 最大宽)；maximum ≤ 0 表示不限。
static func width(content: float, padding: float, minimum: float, maximum: float = 0.0) -> float:
	var wanted: float = maxf(content + padding * 2.0, minimum)
	return minf(wanted, maximum) if maximum > 0.0 else wanted


## 按策略设置标签；文字可在之后改，SHRINK 会随尺寸变化重算。
## SHRINK 反复设字号的标签要传 base（原字号）：设字号会当场触发尺寸变化、先缩一次，再去读就读到缩过的字号。
static func apply(
	label: Label, mode: Mode, floor_ratio: float = SHRINK_FLOOR, base: int = 0
) -> void:
	label.set_meta(_MODE_META, mode)
	label.set_meta(_FLOOR_META, floor_ratio)
	label.clip_text = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	match mode:
		Mode.CLIP:
			label.clip_text = true
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
			label.mouse_filter = Control.MOUSE_FILTER_PASS
		Mode.ELLIPSIS:
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.mouse_filter = Control.MOUSE_FILTER_PASS
		Mode.SHRINK:
			# 不裁的标签最小宽等于全文宽，尺寸会被撑回去、永远缩不了；裁掉后最小宽为 0，宽度由容器给。
			label.clip_text = true
			label.set_meta(
				_BASE_META, base if base > 0 else label.get_theme_font_size(&"font_size")
			)
			# 每次 bind 都是新的 Callable，is_connected 认不出；用标记只接一次。
			if not label.has_meta(_WATCH_META):
				label.set_meta(_WATCH_META, true)
				label.resized.connect(_shrink.bind(label))
		Mode.WRAP:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	refresh(label)


## 撤掉策略：同一个标签换成整段显示（不裁、不省略、不缩）时用，之后的尺寸变化不再缩字。
static func release(label: Label) -> void:
	label.set_meta(_MODE_META, Mode.WRAP)
	label.clip_text = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.tooltip_text = ""


## 文字或字号改过之后调用：更新完整提示、重算缩字号。
static func refresh(label: Label) -> void:
	var mode: int = label.get_meta(_MODE_META, Mode.WRAP)
	if mode == Mode.CLIP or mode == Mode.ELLIPSIS or mode == Mode.SHRINK:
		label.tooltip_text = label.text if overflows(label) else ""
	if mode == Mode.SHRINK:
		_shrink(label)


## 按钮（只有单行省略一种）：放不下时结尾省略号并给完整提示，放得下不挂。不改鼠标过滤与点击；
## 文字改过之后调 refresh_button，尺寸变化自动重算。
static func apply_button(button: Button) -> void:
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not button.has_meta(_WATCH_META):
		button.set_meta(_WATCH_META, true)
		button.resized.connect(refresh_button.bind(button))
	refresh_button(button)


static func refresh_button(button: Button) -> void:
	var own: String = button.get_meta(_TIP_META, "")
	if button.tooltip_text != own:
		return
	own = button.text if button_overflows(button) else ""
	button.set_meta(_TIP_META, own)
	button.tooltip_text = own


## 按钮文字是否放不下：扣掉样式内边距与图标。
static func button_overflows(button: Button) -> bool:
	var font: Font = button.get_theme_font(&"font")
	if font == null or button.size.x <= 0.0:
		return false
	var room: float = button.size.x - button.get_theme_stylebox(&"normal").get_minimum_size().x
	if button.icon != null and not button.expand_icon:
		var icon: int = button.icon.get_width()
		var limit: int = button.get_theme_constant(&"icon_max_width")
		room -= mini(icon, limit) if limit > 0 else icon
		room -= button.get_theme_constant(&"h_separation")
	var size: int = button.get_theme_font_size(&"font_size")
	return font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room + 0.5


## 文字是否比标签宽（按当前字体与字号，单行）。
static func overflows(label: Label) -> bool:
	var font: Font = label.get_theme_font(&"font")
	var size: int = label.get_theme_font_size(&"font_size")
	if font == null or label.size.x <= 0.0:
		return false
	var wanted: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return wanted > room(label) + 0.5


## 标签放文字的宽度：扣掉底框（normal 样式）的左右内边距，与按钮的算法一致（战况条羊皮纸底两侧各留 24）。
static func room(label: Label) -> float:
	return label.size.x - label.get_theme_stylebox(&"normal").get_minimum_size().x


static func _shrink(label: Label) -> void:
	if not is_instance_valid(label) or label.size.x <= 0.0:
		return
	if label.get_meta(_MODE_META, Mode.WRAP) != Mode.SHRINK:
		return
	var font: Font = label.get_theme_font(&"font")
	var base: int = label.get_meta(_BASE_META, label.get_theme_font_size(&"font_size"))
	var floor_ratio: float = label.get_meta(_FLOOR_META, SHRINK_FLOOR)
	if font == null:
		return
	var size: int = base
	var lowest: int = maxi(1, floori(base * floor_ratio))
	var width: float = room(label)
	while (
		size > lowest
		and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width
	):
		size -= 1
	label.add_theme_font_size_override(&"font_size", size)
	var still: bool = (
		font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width + 0.5
	)
	label.text_overrun_behavior = (
		TextServer.OVERRUN_TRIM_ELLIPSIS if still else TextServer.OVERRUN_NO_TRIMMING
	)
	label.tooltip_text = label.text if still else ""
