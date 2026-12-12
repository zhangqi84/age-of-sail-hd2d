# 翻页铆扣（UI-15，用户 2026-10-23 选 A、11-21 再定不做竖滚动条；RC-387）给自排内容用：内容按“单元”（整行、
# 整段文字行）分，滚动只停在单元的顶边，可视区下沿只露到最后一个放得下的单元，上下都不切半行。
# 宿主给出每个单元的上下边，收 moved 后摆内容、裁可视区；本节点只管位置与两颗铆扣。放 ScrollContainer 里的
# 列表用 RivetScroll。
class_name RivetPager
extends Control

## 停到新位置（首个露出的单元变了，或单元表换了）。
signal moved
## 点了铆扣（宿主出声、移焦点）。
signal turned

## 铆扣触点高（1920 设计值的 2/3 档也不低于它）。
const HOT: float = 44.0
## 页数到这么多才写页码（如许可证全文）。
const COUNTED: int = 100

## 翻页时上一页末尾留几个单元接读（长文留一行）。
var overlap: int = 0
## 上沿触点往列表里偏（上面紧挨别的按钮，如帮助页签时用）。
var inward: bool = false
var first: int = 0
var up: FacilityScrollHint
var down: FacilityScrollHint
## 页码“当前／总数”，写在下沿铆扣右边；writer 由宿主给：func(当前: int, 总数: int) -> String，没给不写。
var count: Label
var writer: Callable
var _units: Array[Vector2] = []
var _view: float = 1.0
var _art: ArtResolver
var _k: float = 1.0
var _up_at: Vector2 = Vector2.ZERO
var _down_at: Vector2 = Vector2.ZERO
var _starts: Array[int] = []
## 跳首末、按住连翻的判定（与整行列表共用）。
var _keys: RivetInput = RivetInput.new()


static func make(art: ArtResolver, k: float) -> RivetPager:
	var pager: RivetPager = RivetPager.new()
	pager.name = "RivetPager"
	pager.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pager._art = art
	pager._k = k
	pager.up = FacilityScrollHint.new(false)
	pager.up.name = "RivetUp"
	pager.down = FacilityScrollHint.new(true)
	pager.down.name = "RivetDown"
	for hint: FacilityScrollHint in [pager.up, pager.down]:
		pager.add_child(hint)
	pager.up.pressed.connect(pager._pressed.bind(-1))
	pager.down.pressed.connect(pager._pressed.bind(1))
	for hint: FacilityScrollHint in [pager.up, pager.down]:
		hint.button_down.connect(pager._keys.hold_started)
	pager.count = HdWidgets.line(pager, "", 22, ParchmentSkin.INK, k)
	pager.count.name = "Pages"
	pager.count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pager


## 两颗铆扣中心（本节点坐标，像素）。
func place(up_at: Vector2, down_at: Vector2) -> void:
	_up_at = up_at
	_down_at = down_at
	_refresh()


## 换单元表：units 每项 (上边, 下边)，自上而下；view 是可视区最多多高。位置尽量留在原单元。
func set_units(units: Array[Vector2], view: float) -> void:
	_units = units
	_view = maxf(1.0, view)
	_starts = [0]
	var at: int = 0
	while at < last_first():
		at = mini(last_first(), maxi(at + 1, last_shown(at) + 1 - overlap))
		_starts.append(at)
	first = clampi(first, 0, last_first())
	_refresh()
	moved.emit()


## 滚到底时第一个露出的单元；放得下为 0。
func last_first() -> int:
	var index: int = maxi(0, _units.size() - 1)
	while index > 0 and _units[_units.size() - 1].y - _units[index - 1].x <= _view + 0.5:
		index -= 1
	return index


## 从 from 起最后一个整个露出的单元。
func last_shown(from: int = first) -> int:
	var index: int = from
	while index + 1 < _units.size() and _units[index + 1].y - _units[from].x <= _view + 0.5:
		index += 1
	return index


func overflowing() -> bool:
	return last_first() > 0


func can_back() -> bool:
	return first > 0


func can_on() -> bool:
	return first < last_first()


## 内容要上移多少像素：停在第一个单元时从内容顶算，免得吃掉首行上面的留白。
func offset() -> float:
	return 0.0 if first == 0 or _units.is_empty() else _units[first].x


## 现在露出的高度：到最后一个整单元的下边；全部放得下时就是内容高。
func shown_height() -> float:
	if _units.is_empty():
		return _view
	return minf(_view, _units[last_shown()].y - offset())


func go(index: int) -> void:
	var next: int = clampi(index, 0, last_first())
	if next == first:
		return
	first = next
	_refresh()
	moved.emit()


func step(direction: int) -> void:
	go(first + direction)


## 翻一页：往后从没露出的第一个单元接着（留 overlap 个重叠），往前是它的逆。
func page(direction: int) -> void:
	if direction > 0:
		go(maxi(first + 1, last_shown() + 1 - overlap))
		return
	var tail: int = clampi(first - 1 + overlap, 0, maxi(0, _units.size() - 1))
	var index: int = first
	while index > 0 and _units[tail].y - _units[index - 1].x <= _view + 0.5:
		index -= 1
	go(mini(index, first - 1))


## 让第 index 个单元整个露出来。
func reveal(index: int) -> void:
	var target: int = first
	if index < target:
		target = index
	while index > last_shown(target) and target < index:
		target += 1
	go(target)


## 现在第几页（从 1 起）。
func page_number() -> int:
	var number: int = 0
	for start: int in _starts:
		number += 1 if start <= first else 0
	return maxi(1, number)


func page_count() -> int:
	return maxi(1, _starts.size())


## 跳首末：Home／End，手柄 LT／RT（过半按下的那一下）。吃掉返回真，宿主随后移焦点。
func jump(event: InputEvent) -> bool:
	var side: int = _keys.jump(event)
	if side == 0:
		return false
	go(0 if side < 0 else last_first())
	return true


func _process(delta: float) -> void:
	if up == null:
		return
	var direction: int = _keys.held_turn(delta, up, down)
	if direction != 0:
		page(direction)
		turned.emit()


func _pressed(direction: int) -> void:
	if _keys.click_turns():
		page(direction)
		turned.emit()


func _refresh() -> void:
	if _art == null or up == null:
		return
	# 触点往列表外偏（上沿那颗向上、下沿那颗向下），不压住列表里的行；贴图中心不动。
	var hot: float = maxf(HOT, HOT * _k)
	var half: float = FacilityScrollHint.SLOT_SIZE.y * 1.5 * _k * 0.5
	for hint: FacilityScrollHint in [up, down]:
		var below: bool = hint == down
		var at: Vector2 = _down_at if below else _up_at
		var wide: float = hot * 4.0
		var top: float = at.y - half if below or inward else at.y + half - hot
		hint.visible = overflowing()
		hint.project(
			_art,
			Rect2(Vector2(at.x - wide * 0.5, top).round(), Vector2(wide, hot)),
			1.5 * _k,
			can_on() if below else can_back(),
			at
		)
	count.visible = overflowing() and writer.is_valid() and page_count() >= COUNTED
	if count.visible:
		count.text = writer.call(page_number(), page_count())
		count.reset_size()
		var side: float = FacilityScrollHint.SLOT_SIZE.x * 1.5 * _k * 0.5 + 14.0 * _k
		count.position = (_down_at + Vector2(side, -count.size.y * 0.5)).round()
