# 自动存档角标（11-02 审计 B2，现代化改进，用户批准）：进港自动存档写成功（core app.autosaved）时，
# 画面右下角短时显示一张缩小的存档短讯（乙级短讯卡，用户 2026-11-03 定稿：自动存档角标并入短讯，
# 效果图 local/notice-cards/b/b_a_2_city.png），淡入、停留、淡出，不挡输入、不等按键。原版没有这个提示。
class_name AutosaveBadge
extends CanvasLayer

const LAYER: int = 15
const FADE_IN: float = 0.2
const HOLD: float = 2.0
const FADE_OUT: float = 0.5
## 距安全区右下角（1080p 设计像素）。
const MARGIN: float = 24.0
## 对话框外框超出内容矩形的宽度（1080p 设计像素）。
const DIALOG_FRAME: float = 24.0

## 演出时长倍率；0 表示立即完成（测试）。
var time_scale: float = 1.0
## 当前对话框（全局坐标，没有时为空矩形）：压到时角标挪到它上方（组合根注入）。
var dialog_rect: Callable = func() -> Rect2: return Rect2()
var panel: Control
## 当前小卡内容（NoticeFeed.autosaved），由 content["painter"] 画。
var content: Dictionary = {}
var _art: ArtResolver
var _tween: Tween
var _placed_for: Array = []


func _init() -> void:
	layer = LAYER
	panel = Control.new()
	panel.name = "AutosaveBadge"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.modulate.a = 0.0
	panel.hide()
	panel.draw.connect(_draw_card)
	add_child(panel)


## 显示期间视口、对话框或 HUD 占用区变了就重排（对话框随窗口尺寸重排得比角标晚）。
func _process(_delta: float) -> void:
	if not panel.visible:
		return
	var inputs: Array = [
		get_viewport().get_visible_rect(), dialog_rect.call(), GameHud.reserved_rects()
	]
	if inputs != _placed_for:
		_place()


func set_art(art: ArtResolver) -> void:
	_art = art
	panel.queue_redraw()


func show_badge(card: Dictionary) -> void:
	if not card.get("painter") is NoticeCardPainter:
		return
	content = card
	panel.show()
	_place()
	panel.queue_redraw()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if time_scale <= 0.0 or not is_inside_tree():
		panel.modulate.a = 1.0
		return
	panel.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(panel, "modulate:a", 1.0, FADE_IN * time_scale)
	_tween.tween_interval(HOLD * time_scale)
	_tween.tween_property(panel, "modulate:a", 0.0, FADE_OUT * time_scale)
	_tween.tween_callback(panel.hide)


func _painter() -> NoticeCardPainter:
	var value: Variant = content.get("painter")
	var painter: NoticeCardPainter = null
	if value is NoticeCardPainter:
		painter = value
	return painter


func _draw_card() -> void:
	var painter: NoticeCardPainter = _painter()
	if painter != null and _art != null:
		painter.paint(panel, content, _art, 1.0)


func _place() -> void:
	if not is_inside_tree():
		return
	_placed_for = [get_viewport().get_visible_rect(), dialog_rect.call(), GameHud.reserved_rects()]
	var painter: NoticeCardPainter = _painter()
	if painter != null:
		panel.size = painter.card_size(UiScale.factor / 1.5)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var margin: float = UiScale.px(MARGIN)
	var size: Vector2 = panel.size
	var rect: Rect2 = Rect2(safe.end - size - Vector2(margin, margin), size)
	# 让开 HUD 占用区（港内右下的城市菜单按钮等）：压到了就挪到它上方（效果图 b_a_2_city）。
	for pass_index: int in 4:
		var moved: bool = false
		for taken: Rect2 in GameHud.reserved_rects():
			if rect.intersects(taken.grow(margin * 0.5)):
				rect.position.y = taken.position.y - margin - size.y
				moved = true
		if not moved:
			break
	# 对话框的黄铜外框比内容矩形大一圈，避让时外扩。
	var dialog: Rect2 = dialog_rect.call()
	if dialog.has_area():
		dialog = dialog.grow(UiScale.px(DIALOG_FRAME))
	if dialog.has_area() and rect.intersects(dialog):
		rect.position = Vector2(
			minf(rect.position.x, dialog.end.x - size.x), dialog.position.y - margin - size.y
		)
	panel.position = rect.position
