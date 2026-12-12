# hd2d.md §11.4、线框 hd2d_battle.svg / hd2d_duel.svg：海战与单挑的界面补件，挂在 CombatOverlay 上。
# 1. 状态文字（风向、风力、回合）垫一块 UI 皮肤的羊皮纸框（PanelContainer 的 window.normal），
#    深色字落在浅色底上，不再压在深色背景上。
# 2. 右栏分上下两块：上为命令菜单（CombatOverlay.panel，只在等待输入时出现），下为信息栏
#    （舰船信息 / 交锋信息 + 最近的战斗记录）。信息栏只显示视图已拿到的查询结果与已播放的事件文字。
class_name Hd2dCombatPanels
extends RefCounted

const LOG_LINES: int = 6
## 命令菜单占右栏高度的比例；其余给信息栏。
const COMMAND_SHARE: float = 0.55
var overlay: CombatOverlay
var status_box: PanelContainer
var info: PanelContainer
var info_text: Label
var log_text: Label
var _log: Array[String] = []


func _init(owner: CombatOverlay) -> void:
	overlay = owner
	status_box = PanelContainer.new()
	status_box.name = "StatusBox"
	status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.root.add_child(status_box)
	overlay.root.move_child(status_box, overlay.status.get_index())
	info = PanelContainer.new()
	info.name = "InfoPanel"
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.root.add_child(info)
	var column: VBoxContainer = VBoxContainer.new()
	info.add_child(column)
	info_text = Label.new()
	info_text.name = "Info"
	info_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(info_text)
	column.add_child(HSeparator.new())
	log_text = Label.new()
	log_text.name = "Log"
	log_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(log_text)
	# 尚未请求命令时不显示空的命令框；命令框出现或收起时重排右栏。
	overlay.panel.hide()
	overlay.panel.visibility_changed.connect(layout)


## 重排右栏与状态底板；先让 CombatOverlay 按整栏排好，再切出信息栏，可重复调用。
## 等待命令时命令框在上、信息栏在下；没有命令时信息栏占整栏。
func layout() -> void:
	overlay.layout()
	var column: Rect2 = Rect2(overlay.panel.position, overlay.panel.size)
	var gap: float = UiScale.px(8)
	var command_height: float = 0.0
	if overlay.panel.visible:
		command_height = floorf(column.size.y * COMMAND_SHARE)
		overlay.panel.size = Vector2(column.size.x, command_height)
		command_height += gap
	info.position = Vector2(column.position.x, column.position.y + command_height)
	info.size = Vector2(column.size.x, maxf(1, column.size.y - command_height))
	overlay.frame_scroll.layout(UiScale.factor, 0)
	UiScale.control_font(info_text, 16)
	UiScale.control_font(log_text, 14)
	_fit_status(Rect2(overlay.status.position, overlay.status.size))


## 状态底板按文字行数取高，文字缩进到框体的内容边距之内（不压在花边上）。
## area 为 CombatOverlay.layout() 给状态文字的区域；状态文字改动后重新调用 layout()。
func _fit_status(area: Rect2) -> void:
	var frame: StyleBox = status_box.get_theme_stylebox(&"panel")
	var inset: Vector2 = Vector2(UiScale.px(12), UiScale.px(8))
	if frame != null:
		inset = Vector2(
			maxf(inset.x, frame.get_content_margin(SIDE_LEFT)),
			maxf(inset.y, frame.get_content_margin(SIDE_TOP))
		)
	overlay.status.position = area.position + inset
	overlay.status.size.x = maxf(1, area.size.x - inset.x * 2.0)
	# 高度置 0 后 Label 自行撑到换行后的最小高度；底板按文字实际大小外扩内容边距。
	overlay.status.size.y = 0.0
	status_box.position = area.position
	status_box.size = Vector2(
		maxf(area.size.x, overlay.status.size.x + inset.x * 2.0),
		maxf(overlay.status.size.y, overlay.status.get_line_height()) + inset.y * 2.0
	)


func set_info(text: String) -> void:
	info_text.text = text


## 记一条已播放的战斗记录；只保留最近 LOG_LINES 条，新的在下。
func push_log(text: String) -> void:
	if text.is_empty():
		return
	_log.append(text)
	while _log.size() > LOG_LINES:
		_log.pop_front()
	log_text.text = "\n".join(_log)


func log_lines() -> Array[String]:
	return _log.duplicate()


func rects() -> Array[Rect2]:
	return [info.get_global_rect(), status_box.get_global_rect()]
