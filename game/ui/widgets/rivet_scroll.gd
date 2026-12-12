# 翻页铆扣（UI-15，用户 2026-10-23 选方案 A；11-21 再定全游戏长列表统一用它、不做竖滚动条）挂到任意
# ScrollContainer 上：藏起原生滚动条，在滚动区上下沿（横向为左右沿）正中钉 FacilityScrollHint，能往哪边滚
# 哪边的铆扣才亮；点铆扣翻一页（或按 step 翻），滚轮、触屏拖动照旧由 ScrollContainer 处理。
# 与 FrameScrollController 的区别：不接管整行吸附、焦点与指针归属，只管铆扣，供 A3 整屏面板这类自排内容用。
class_name RivetScroll
extends Node

## 触点高（1920 设计值的一半，与 FrameScrollController 的 44pt 同口径），宽取槽宽的四倍。
const HOT: float = 44.0

var scroll: ScrollContainer
var horizontal: bool = false
## 每次翻多少像素；0 为一屏减一点重叠。
var step: float = 0.0
## 铆扣中心从滚动区边沿再往外推多少像素（滚动区上下另留了铆扣带时用，铆扣落在带里、不压行内控件）。
var outset: float = 0.0
var up: FacilityScrollHint
var down: FacilityScrollHint
var _art: ArtResolver


## 挂上铆扣：本节点和两颗铆扣都挂在 scroll 下随它释放；铆扣设为 top_level、按全局坐标摆，父节点是容器也不会
## 被重排。
static func attach(
	target: ScrollContainer, art: ArtResolver, sideways: bool = false, page: float = 0.0
) -> RivetScroll:
	var rivets: RivetScroll = RivetScroll.new()
	rivets.name = "Rivets"
	rivets.scroll = target
	rivets.horizontal = sideways
	rivets.step = page
	rivets._art = art
	if sideways:
		target.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		target.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	else:
		target.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		target.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	target.add_child(rivets)
	return rivets


## 列表放不下时，可视高度取 limit 内能整行放下的最大高度（按各行最小高与行距累加），免得最后一行被切半、
## 铆扣落在行中间（主导 11-22）。放得下时原样返回 limit。
static func whole_rows(list: Container, limit: float) -> float:
	var gap: float = float(list.get_theme_constant(&"separation"))
	var bottom: float = 0.0
	var fits: float = 0.0
	for child: Node in list.get_children():
		var row: Control = child as Control
		if row == null or not row.visible:
			continue
		bottom += row.get_combined_minimum_size().y
		if bottom > limit + 0.5:
			return fits if fits > 0.0 else limit
		fits = bottom
		bottom += gap
	return limit


func _ready() -> void:
	up = FacilityScrollHint.new(false)
	up.name = "%sRivetBack" % scroll.name
	down = FacilityScrollHint.new(true)
	down.name = "%sRivetOn" % scroll.name
	for hint: FacilityScrollHint in [up, down]:
		hint.top_level = true
		scroll.add_child.call_deferred(hint, false, Node.INTERNAL_MODE_BACK)
	up.pressed.connect(turn.bind(-1))
	down.pressed.connect(turn.bind(1))
	var bar: ScrollBar = _bar()
	bar.value_changed.connect(func(_value: float) -> void: refresh(), CONNECT_DEFERRED)
	bar.changed.connect(refresh, CONNECT_DEFERRED)
	scroll.item_rect_changed.connect(refresh, CONNECT_DEFERRED)
	scroll.visibility_changed.connect(refresh, CONNECT_DEFERRED)
	refresh.call_deferred()


func _exit_tree() -> void:
	for hint: FacilityScrollHint in [up, down]:
		if is_instance_valid(hint):
			hint.queue_free()


func _bar() -> ScrollBar:
	return scroll.get_h_scroll_bar() if horizontal else scroll.get_v_scroll_bar()


## 往前（-1）或往后（1）翻一页。
func turn(direction: int) -> void:
	var page: float = step if step > 0.0 else _view() * 0.9
	var bar: ScrollBar = _bar()
	bar.value = clampf(bar.value + direction * page, bar.min_value, bar.max_value - bar.page)
	refresh()


func _view() -> float:
	return scroll.size.x if horizontal else scroll.size.y


func can_back() -> bool:
	return _bar().value > _bar().min_value + 0.5


func can_on() -> bool:
	var bar: ScrollBar = _bar()
	return bar.value + bar.page < bar.max_value - 0.5


func refresh() -> void:
	if not is_instance_valid(up) or not is_instance_valid(down) or not up.is_inside_tree():
		return
	var bar: ScrollBar = _bar()
	var overflowing: bool = bar.max_value - bar.min_value > bar.page + 0.5
	var factor: float = UiScale.factor if UiScale.factor > 0.0 else 1.5
	var hot: float = HOT * factor / 1.5
	var rect: Rect2 = scroll.get_global_rect()
	# 美术解析器：挂的时候给的优先，没给就取当前 HD 皮肤的；都没有（经典皮肤、无头用例）不画铆扣。
	var art: ArtResolver = _art if _art != null else HdMenuLayout.art
	for hint: FacilityScrollHint in [up, down]:
		var forward: bool = hint == down
		hint.visible = overflowing and scroll.is_visible_in_tree() and art != null
		if art == null:
			continue
		var push: float = outset if forward else -outset
		var center: Vector2 = (
			Vector2((rect.end.x if forward else rect.position.x) + push, rect.get_center().y)
			if horizontal
			else Vector2(rect.get_center().x, (rect.end.y if forward else rect.position.y) + push)
		)
		# 触点：竖排宽四倍、高一倍；横向反过来（竖长条）。按钮本身不转（转了点不中），只把凹槽与铆扣贴图
		# 绕各自中心转 90 度，箭头朝左右。
		var side: Vector2 = Vector2(hot, hot * 4.0) if horizontal else Vector2(hot * 4.0, hot)
		var area: Rect2 = Rect2(center - side * 0.5, side)
		hint.project(art, area, factor, can_on() if forward else can_back(), center)
		for picture: Node in hint.get_children():
			if picture is TextureRect:
				var rect_picture: TextureRect = picture as TextureRect
				rect_picture.pivot_offset = rect_picture.size * 0.5
				rect_picture.rotation = (-PI * 0.5) if horizontal else 0.0
