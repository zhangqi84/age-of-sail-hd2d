# 短讯卡队列（B1 委托卡起；乙级短讯卡用户 2026-11-03 定稿“甲 羊皮纸短笺”，效果图主检出 local/notice-cards/b/）。
# 右对齐停在齿轮下方，最多叠 MAX_VISIBLE 张：新卡在最上，旧的依次下移、压暗；再多的排队，
# 在最后一张下面挂“另有 N 条”小签。同一合并键 1 秒内再来时替换前一张的内容。
# 每张从右侧滑入 0.25 秒，停够画法给的秒数（短讯 3 秒、委托卡 4 秒）后滑出 0.2 秒，下面的卡往上补位；
# 鼠标停在任一张卡上时全部暂停，移开后每张至少再停 2 秒；点卡片收起那一张，确认、取消键收起最早那张。
# 对话、菜单在场时新卡先等（eager 的卡除外：道具店买卖短讯在柜台上当场出）。卡片只拦自己范围内的鼠标，不暂停航行，不挡菜单。卡片的样子由 content["painter"] 画。
# 设施里右上是立绘的头（用户 11-05）：改到左下，从左侧滑入，一次一张，避开对白框和菜单。
# 城内、海上对白框在场时不压它：放不下的卡换到左边一列，对白框收起再回到一列。
class_name NoticeCards
extends CanvasLayer


## 一张在画面上的卡。
class Slot:
	extends RefCounted
	var card: Control
	var content: Dictionary
	var left: float = 0.0
	var settle: float = 1.0
	var leaving: bool = false
	var tween: Tween

	func painter() -> NoticeCardPainter:
		var value: Variant = content.get("painter")
		var result: NoticeCardPainter = null
		if value is NoticeCardPainter:
			result = value
		return result


const LAYER: int = 15
const MAX_VISIBLE: int = 3
## 新卡在最上，旧的依次下移、亮度压到这个比例（规格 notice_card/README.md 一节“交互”）。
const OLDER: float = 0.86
## 同一合并键的短讯在这么多毫秒内再来，替换前一张的内容（连升两级只留最终值）。
const MERGE_MS: int = 1000
## 1920 像素：卡右沿离安全区右边、第一张上沿 y、卡与卡的间距。
const RIGHT: float = 30.0
const TOP: float = 112.0
const GAP: float = 18.0
## “另有 N 条”小签（1920 像素）：宽、高、离上一张卡的距离、字号。
const MORE_SIZE: Vector2 = Vector2(166, 42)
const MORE_GAP: float = 14.0
const MORE_FONT: float = 20.0
const SLIDE_IN: float = 0.25
const SLIDE_OUT: float = 0.2
const SHIFT: float = 0.2
## 居中卡弹入：起始缩放与时长（秒）。
const POP_FROM: float = 0.86
const POP_IN: float = 0.22
## 悬停移开后至少再停的秒数。
const RESUME: float = 2.0
## 滑出画面后再多走的距离（1920 像素），免得投影留在边上。
const OFFSCREEN: float = 40.0

## 演出时长倍率；0 表示立即到位、不自动收起（测试与截图）。
var time_scale: float = 1.0
## 为 true 时先不出新卡，也不接确认、取消键（组合根注入：对话框、菜单在场）。
var blocked: Callable = func() -> bool: return false
## 为 true 时整叠短讯先藏起（组合根注入：居中发现物卡等整屏卡亮着，主导 11-19 酒-11）；计时照走。
var covered: Callable = func() -> bool: return false
## 设施里要避开的矩形：对白框、菜单、左下提示条（组合根注入；没有的项为空矩形）；空数组表示不在设施里，卡片照常右上。
var avoid: Callable = func() -> Array[Rect2]: return []
## 对白框的矩形，没有对白框时为空（组合根注入）。
var box: Callable = func() -> Rect2: return Rect2()
## “另有 N 条”的文字（组合根注入 GameUi.label；参数为条数）。
var more_text: Callable = func(count: int) -> String: return "+%d" % count
## 画面上的卡，自上而下。
var slots: Array[Slot] = []
var more: Control
var _queue: Array[Dictionary] = []
## 最近一次量到的柜台范围（avoid 的菜单矩形）：成交那一刻柜台关了又开、量不到，留在柜台的卡照它摆（RC-401）。
var _desk_area: Rect2 = Rect2()
var _art: ArtResolver
var _hovered: int = 0
## 上次排版时的视口尺寸与倍率；变了就按新倍率重排（窗口缩放、切分辨率）。
var _placed_for: Array = []
## 上次排版时的对白框；变了就让卡滑到新位置。
var _placed_box: Rect2 = Rect2()


func _init() -> void:
	layer = LAYER
	more = Control.new()
	more.name = "NoticeMore"
	more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	more.hide()
	more.draw.connect(_draw_more)
	add_child(more)


func set_art(art: ArtResolver) -> void:
	_art = art
	for slot: Slot in slots:
		slot.card.queue_redraw()
	more.queue_redraw()


## content 必须带 painter（NoticeCardPainter），其余字段由画法自己读。空字典不入队。
func push(content: Dictionary) -> void:
	if content.is_empty() or not content.get("painter") is NoticeCardPainter:
		return
	var now: int = Time.get_ticks_msec()
	var key: String = content.get("merge", "")
	if not key.is_empty() and _merge(key, content, now):
		return
	var stamped: Dictionary = content.duplicate()
	stamped["pushed_at"] = now
	_queue.append(stamped)
	# eager 的卡（道具店买卖）在成交那一刻柜台正关了又开：等下一帧（_process 补位）再上屏，免得先落在
	# 柜台左下、再跳到柜台右边。
	if not stamped.get("eager", false):
		_fill()


## 画面上或队列里有同一合并键、MERGE_MS 内推入的短讯：换成新内容并重新计时。
## eager 的卡（道具店买卖）只要同键的还在画面上或队列里就替换，连买不排长队。
func _merge(key: String, content: Dictionary, now: int) -> bool:
	var window: int = MERGE_MS * 1000000 if content.get("eager", false) else MERGE_MS
	for slot: Slot in slots:
		var at: int = slot.content.get("pushed_at", -MERGE_MS * 2)
		if not slot.leaving and slot.content.get("merge", "") == key and now - at <= window:
			slot.content = content.duplicate()
			slot.content["pushed_at"] = now
			slot.left = maxf(slot.left, slot.painter().hold_seconds(content))
			# 新内容可能更宽（连买 ×N、卖出带金额的卡按内容定宽）：重算尺寸再摆。
			slot.card.size = slot.painter().card_size(_k())
			slot.card.pivot_offset = slot.card.size * 0.5
			slot.card.queue_redraw()
			_arrange()
			return true
	for index: int in _queue.size():
		var at: int = _queue[index].get("pushed_at", -MERGE_MS * 2)
		if _queue[index].get("merge", "") == key and now - at <= window:
			var stamped: Dictionary = content.duplicate()
			stamped["pushed_at"] = now
			_queue[index] = stamped
			return true
	return false


## 居中卡（道具店买卖）在画面上或排队待出：对白等它收起再出（RC-401）。
func centered_busy() -> bool:
	for slot: Slot in slots:
		if _centered(slot) and not slot.leaving:
			return true
	return _queue.any(func(item: Dictionary) -> bool: return item.get("center", false))


## 还在排队、没上画面的条数。
func pending() -> int:
	return _queue.size()


## 画面上的卡的内容，自上而下（不含正在滑出的）。
func showing() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot: Slot in slots:
		if not slot.leaving:
			result.append(slot.content)
	return result


func _process(delta: float) -> void:
	visible = not covered.call()
	if not slots.is_empty() and _layout_key() != _placed_for:
		_relayout()
	if not slots.is_empty() and box.call() != _placed_box:
		_placed_box = box.call()
		_arrange()
	var rects: Array[Rect2] = avoid.call()
	if rects.size() > 1 and rects[1].has_area():
		_desk_area = rects[1]
	_fill()
	if time_scale <= 0.0 or _hovered > 0:
		return
	for slot: Slot in slots.duplicate():
		if slot.leaving or slot.tween != null:
			continue
		slot.left -= delta / time_scale
		if slot.left <= 0.0:
			_dismiss(slot)


## 收起最早的那张，即最下面一张（滑出后排队的补进来）。
func dismiss() -> void:
	for index: int in range(slots.size() - 1, -1, -1):
		if not slots[index].leaving:
			_dismiss(slots[index])
			return


func _dismiss(slot: Slot) -> void:
	if slot.leaving:
		return
	slot.leaving = true
	_kill(slot)
	if time_scale <= 0.0 or not is_inside_tree():
		_remove(slot)
		return
	slot.tween = create_tween()
	if _centered(slot):
		slot.tween.tween_property(slot.card, "modulate:a", 0.0, SLIDE_OUT)
	else:
		slot.tween.tween_property(
			slot.card, "position:x", _away(slot.card, slot.card.position.x), SLIDE_OUT
		)
	slot.tween.tween_callback(_remove.bind(slot))


func _remove(slot: Slot) -> void:
	_kill(slot)
	if slot.card.get_global_rect().has_point(slot.card.get_global_mouse_position()):
		_hovered = maxi(0, _hovered - 1)
	slots.erase(slot)
	slot.card.queue_free()
	_fill()
	_arrange()


func _visible_count() -> int:
	return slots.filter(func(slot: Slot) -> bool: return not slot.leaving).size()


## 有空位就把排队的卡补上画面。
func _fill() -> void:
	if not is_inside_tree():
		return
	var added: bool = false
	while not _queue.is_empty() and _visible_count() < (1 if _in_facility() else MAX_VISIBLE):
		# eager 的卡（道具店买卖短讯）在柜台菜单在场时也立刻出，买了当场看得到（用户 11-26）。
		if blocked.is_valid() and blocked.call() and not _queue[0].get("eager", false):
			break
		var content: Dictionary = _queue.pop_front()
		_enter(content)
		added = true
	if added:
		_placed_for = _layout_key()
		_placed_box = box.call()
		_arrange()
	_update_more()


func _enter(content: Dictionary) -> void:
	var slot: Slot = Slot.new()
	slot.content = content
	var painter: NoticeCardPainter = slot.painter()
	slot.left = painter.hold_seconds(content)
	slot.card = Control.new()
	slot.card.name = "NoticeCard"
	slot.card.size = painter.card_size(_k())
	slot.card.draw.connect(_draw_card.bind(slot))
	if _centered(slot):
		# 居中卡（道具店买卖）不吃输入：点“购买”直接生效，点击或任意键另由 _input 收起它。
		slot.card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		slot.card.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.card.gui_input.connect(_card_input.bind(slot))
		slot.card.mouse_entered.connect(func() -> void: _hovered += 1)
		slot.card.mouse_exited.connect(_unhover)
	add_child(slot.card)
	slots.insert(0, slot)
	var rest: Vector2 = _rest(0)
	var settle: float = painter.settle_seconds(content)
	if time_scale <= 0.0:
		slot.card.position = rest
		return
	if _centered(slot):
		_pop_in(slot, rest)
		return
	slot.settle = 0.0 if settle > 0.0 else 1.0
	slot.card.position = Vector2(_away(slot.card, rest.x), rest.y)
	slot.tween = create_tween()
	slot.tween.tween_property(slot.card, "position:x", rest.x, SLIDE_IN).set_ease(Tween.EASE_OUT)
	slot.tween.set_trans(Tween.TRANS_CUBIC)
	if settle > 0.0:
		slot.tween.tween_method(_set_settle.bind(slot), 0.0, 1.0, settle)
	slot.tween.tween_callback(_landed.bind(slot))


## 滑入途中离开了设施或对白框有变时，x 没有跟着改，落定后补上。
func _landed(slot: Slot) -> void:
	slot.tween = null
	_arrange()


## 居中卡：轻微弹入（略小、透明 → 原大、不透明，略过冲）。
func _pop_in(slot: Slot, rest: Vector2) -> void:
	slot.card.position = rest
	slot.card.pivot_offset = slot.card.size * 0.5
	slot.card.scale = Vector2.ONE * POP_FROM
	slot.card.modulate.a = 0.0
	slot.tween = create_tween().set_parallel()
	slot.tween.tween_property(slot.card, "scale", Vector2.ONE, POP_IN).set_trans(Tween.TRANS_BACK)
	slot.tween.tween_property(slot.card, "modulate:a", 1.0, POP_IN * 0.6)
	slot.tween.chain().tween_callback(_landed.bind(slot))


static func _centered(slot: Slot) -> bool:
	return slot.content.get("center", false)


## 居中卡停在菜单（单货柜台）范围的正中。成交那一刻柜台关了又开、量不到时：卡标了 desk（柜台还会重开）
## 就照最近量到的柜台摆，首帧就在柜台正中不横跳；没标（卖空、买满，柜台不再开）或不在设施里停在安全区正中。
func _center_rest(size: Vector2, content: Dictionary) -> Vector2:
	var rects: Array[Rect2] = avoid.call()
	var area: Rect2 = _safe()
	# 成交卡铺开（主导 11-26）：标了 screen 的（码头、造船厂，柜台不再开的交易所）停整屏正中，不跟菜单。
	if content.get("screen", false):
		return (area.get_center() - size * 0.5).round()
	if rects.size() > 1 and rects[1].has_area():
		area = rects[1]
	elif content.get("desk", false) and _desk_area.has_area():
		area = _desk_area
	return (area.get_center() - size * 0.5).round()


## 居中卡在场时，任意点击或按键立即收起它；事件照常往下传（点“购买”仍然生效）。
func _input(event: InputEvent) -> void:
	var pressed: bool = (
		(
			event is InputEventMouseButton
			or event is InputEventKey
			or event is InputEventJoypadButton
		)
		and event.is_pressed()
		and not event.is_echo()
	)
	if not pressed:
		return
	for slot: Slot in slots.duplicate():
		if _centered(slot) and not slot.leaving:
			_dismiss(slot)


## 第 index 张停稳的左上角：自上而下叠放，卡右沿离安全区右边 RIGHT。
func _rest(index: int) -> Vector2:
	if _centered(slots[index]):
		return _center_rest(slots[index].card.size, slots[index].content)
	if _in_facility():
		return _facility_rest(slots[index].card.size)
	var k: float = _k()
	var top: float = _safe().position.y + TOP * k
	var panel: Rect2 = box.call()
	var limit: float = panel.position.y - GAP * k if panel.has_area() else INF
	var right: float = _right_edge()
	var y: float = top
	for before: int in index + 1:
		var size: Vector2 = slots[before].card.size
		if before > 0 and y + size.y > limit:
			right -= size.x + GAP * k
			y = top
		if before == index:
			return Vector2(right - size.x, y)
		y += size.y + GAP * k
	return Vector2(right, y)


## 设施里的停靠点：左下角；压到菜单就挪到菜单右边，压到左下提示条（证书卡的“收起”等）、对白框就抬到它上方。
func _facility_rest(size: Vector2) -> Vector2:
	var k: float = _k()
	var gap: float = GAP * k
	var safe: Rect2 = _safe()
	var at: Vector2 = Vector2(safe.position.x + RIGHT * k, safe.end.y - RIGHT * k - size.y)
	var rects: Array[Rect2] = avoid.call()
	if rects.size() > 1 and Rect2(at, size).grow(gap).intersects(rects[1]):
		at.x = rects[1].end.x + gap
	# 主导 11-16：短讯统一左下，叠在左下提示条上方，不与它重叠（第三项，没有时为空矩形）。
	# A3 酒-10：提示条本身可能已挪到对白框上方（酒馆加宽对白框），抬过对白框后要再避一次提示条，
	# 所以几块区域反复检查到都不重叠为止。
	var blocks: Array[Rect2] = [rects[0]]
	if rects.size() > 2:
		blocks.append(rects[2])
	blocks.append(box.call())
	for round: int in blocks.size() + 1:
		var moved: bool = false
		for block: Rect2 in blocks:
			if block.has_area() and Rect2(at, size).grow(gap).intersects(block):
				at.y = block.position.y - gap - size.y
				moved = true
		if not moved:
			break
	return at


## 滑出后的 x：设施里往左，其余往右。
## 滑入滑出的画外起点：设施里从左侧；停在画面右半（单货柜台在场时挪到柜台右边）就从右侧，不横穿柜台。
func _away(card: Control, at: float) -> float:
	var right_half: bool = at + card.size.x * 0.5 > _safe().get_center().x
	if _in_facility() and not right_half:
		return _safe().position.x - card.size.x - OFFSCREEN * _k()
	return _right_edge() + OFFSCREEN * _k()


func _in_facility() -> bool:
	var rects: Array[Rect2] = avoid.call()
	return not rects.is_empty()


## 收起或补进后，留在画面上的卡往上补位（滑入中的卡只改 y）。
func _arrange() -> void:
	var live: Array[Slot] = []
	for slot: Slot in slots:
		if not slot.leaving:
			live.append(slot)
	slots.assign(live + slots.filter(func(slot: Slot) -> bool: return slot.leaving))
	for index: int in live.size():
		var slot: Slot = live[index]
		if not _centered(slot):  # 居中卡的透明度归弹入演出管
			slot.card.modulate = Color.WHITE if index == 0 else Color(OLDER, OLDER, OLDER)
		var rest: Vector2 = _rest(index)
		if slot.tween != null:
			rest.x = slot.card.position.x
		if slot.card.position.is_equal_approx(rest):
			continue
		# 居中卡（道具店买卖）合并换宽时就地定位，不滑：中心逐帧不动（主导 11-26）。
		if time_scale <= 0.0 or not is_inside_tree() or _centered(slot):
			slot.card.position = rest
			continue
		var shift: Tween = create_tween()
		shift.tween_property(slot.card, "position", rest, SHIFT).set_ease(Tween.EASE_OUT)
	_update_more()


func _layout_key() -> Array:
	return [get_viewport().get_visible_rect().size, UiScale.factor, avoid.call()]


## 倍率或视口变了：每张卡按新倍率取尺寸，停稳的卡直接落到新位置（演出中的下一帧照常走到新终点）。
func _relayout() -> void:
	_placed_for = _layout_key()
	for slot: Slot in slots:
		var painter: NoticeCardPainter = slot.painter()
		slot.card.size = painter.card_size(_k())
		slot.card.queue_redraw()
	var index: int = 0
	for slot: Slot in slots:
		if slot.leaving:
			continue
		if slot.tween == null:
			slot.card.position = _rest(index)
		index += 1
	_update_more()


func _update_more() -> void:
	# 主导 11-19（酒馆拍图）：画面上一张卡都没有（排队的被对话框挡着）时不挂小签，免得右上角空悬“另有 N 条”。
	if _queue.is_empty() or not is_inside_tree() or _visible_count() == 0:
		more.hide()
		return
	var k: float = _k()
	more.size = MORE_SIZE * k
	var last: int = _visible_count() - 1
	more.position = Vector2(_right_edge() - more.size.x, _safe().position.y + TOP * k)
	if last >= 0:
		var rest: Vector2 = _rest(last)
		var size: Vector2 = slots[last].card.size
		more.position = rest + Vector2(size.x - more.size.x, size.y + MORE_GAP * k)
	if _in_facility() and not slots.is_empty():
		var card: Control = slots[0].card
		more.position = card.position + Vector2(0, -more.size.y - MORE_GAP * k)
	more.show()
	more.queue_redraw()


func _set_settle(value: float, slot: Slot) -> void:
	slot.settle = value
	slot.card.queue_redraw()


func _kill(slot: Slot) -> void:
	if slot.tween != null and slot.tween.is_valid():
		slot.tween.kill()
	slot.tween = null
	slot.settle = 1.0


func _unhover() -> void:
	_hovered = maxi(0, _hovered - 1)
	for slot: Slot in slots:
		slot.left = maxf(slot.left, RESUME)


func _card_input(event: InputEvent, slot: Slot) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_dismiss(slot)
		slot.card.accept_event()


## 确认、取消键（手柄 A、B）收起最早那张：只在没有菜单、对话等在场时接，免得抢它们的键。
func _unhandled_input(event: InputEvent) -> void:
	if _visible_count() == 0 or (blocked.is_valid() and blocked.call()):
		return
	for action: StringName in [&"app_confirm", &"app_cancel"]:
		if GameInputActions.pressed(event, action):
			dismiss()
			get_viewport().set_input_as_handled()
			return


func _draw_card(slot: Slot) -> void:
	var painter: NoticeCardPainter = slot.painter()
	if painter != null and _art != null:
		painter.paint(slot.card, slot.content, _art, slot.settle)


func _draw_more() -> void:
	var text: String = more_text.call(_queue.size())
	NoticeCardPainter.tag(more, _art, text, MORE_FONT * _k())


func _k() -> float:
	return UiScale.factor / 1.5


func _safe() -> Rect2:
	return DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)


func _right_edge() -> float:
	return _safe().end.x - RIGHT * _k()
