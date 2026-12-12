# DEC-NAME-INPUT：系统文本输入的姓名整理与缺字检查（GameUi 姓名输入共用）。
class_name NameText
extends RefCounted

## 姓名末尾的全角空格（原码8130）照旧去掉。
const BLANK: String = "　"


## 只留可打印字符（去掉 C0、C1 控制字符）。
static func printable(value: String) -> String:
	var filtered: String = ""
	for character: String in value:
		var code: int = character.unicode_at(0)
		if code >= 32 and (code < 127 or code > 159):
			filtered += character
	return filtered


## 去掉首尾空白和末尾全角空格。
static func trim(value: String) -> String:
	var trimmed: String = value.strip_edges()
	while trimmed.ends_with(BLANK):
		trimmed = trimmed.left(-1).strip_edges()
	return trimmed


## value 里任一字体（含后备字体）显示不了的字，按出现顺序去重。
static func missing(value: String, fonts: Array[Font]) -> String:
	var result: String = ""
	for character: String in value:
		if result.contains(character):
			continue
		for font: Font in fonts:
			if not shows(font, character.unicode_at(0)):
				result += character
				break
	return result


static func shows(font: Font, code: int) -> bool:
	if font.has_char(code):
		return true
	for fallback: Font in font.fallbacks:
		if shows(fallback, code):
			return true
	return false


## GameUi 在原生 GUI 之前当“返回”处理的输入：各层的右键；名称输入时还有 Esc 与手柄取消（RC-305：
## 输入框有焦点时 LineEdit 先吃掉 Esc）。取消键里的“0”在输入框里是字，不算。
static func back_event(kind: StringName, event: InputEvent) -> bool:
	if not GameInputActions.pressed(event, &"app_cancel"):
		return false
	if event is InputEventMouseButton:
		return true
	if kind != &"name":
		return false
	return not event is InputEventKey or (event as InputEventKey).keycode == KEY_ESCAPE


## 输入框取焦点并进编辑（RC-305）：拿焦点时还有键按着（按住方向键、确认键选中后弹出输入），LineEdit
## 不会自动进编辑，打字与 Return 会漏给界面快捷键（“0”成了取消）。select 为真时全选预填文字。
static func focus(edit: LineEdit, select: bool = false) -> void:
	edit.grab_focus()
	edit.edit()
	if select:
		edit.select_all()
