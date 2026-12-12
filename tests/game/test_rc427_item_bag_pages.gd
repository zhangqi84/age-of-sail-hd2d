# 验收：无（RC-427 回归：港内随身物超过三行时卡格溢出纸框、盖住底边说明，滚轮/PageDown/End 翻不过去）
# 长列表统一规则（UI-15，用户 11-21：翻页铆扣，不做竖滚动条）：满 20 槽、20 种不同道具，卡格只露在纸框内、
# 不压底边说明；滚轮、PageDown、End、点下沿铆扣都能翻到最后一张，且最后一张能真实点中。1920 与 1280 两档。
# 用户 11-30 看图：铆扣与首末行之间留空（不加滚动条，与长列表统一）。
extends HdReleaseTest

## 随身物上限（EconomyService.BATTLE_ITEM_SLOTS）。
const SLOTS: int = 20

var host: GameUi
var saved: Array = []
var answers: Array[Choice] = []


func before_each() -> void:
	await super.before_each()
	saved = [
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		UiScale.factor,
		UiScale.viewport_factor,
		UiScale.user_factor,
		UiScale.device_factor
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.bottom_align = true
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	answers.clear()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	UiScale.factor = saved[3]
	UiScale.viewport_factor = saved[4]
	UiScale.user_factor = saved[5]
	UiScale.device_factor = saved[6]
	await super.after_each()


func test_full_bag_pages_at_1920() -> void:
	await _check(Vector2i(1920, 1080))


func test_full_bag_pages_at_1280() -> void:
	await _check(Vector2i(1280, 720))


## 放得下（6 种道具两行）时不出铆扣，小卡照旧贴格顶。
func test_fitting_bag_has_no_scroll_bar() -> void:
	get_window().size = Vector2i(1920, 1080)
	await wait_process_frames(3)
	HdMenuLayout.anchor = Rect2(Vector2(1200, 128), Vector2(360, 800))
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var task: Callable = func() -> void: answers.append(await host.choose(_full(6)))
	task.call()
	await wait_process_frames(4)
	var bag: ItemBagView = host.item_bag
	var pager: RivetPager = bag.get_node(^"Paper/RivetPager") as RivetPager
	assert_false(pager.overflowing(), "放得下不翻页")
	var cell: Control = bag._cards[0].get_parent_control()
	assert_almost_eq(
		bag._cards[0].get_global_rect().position.y, cell.get_global_rect().position.y, 0.5, "贴格顶"
	)


func _check(size: Vector2i) -> void:
	get_window().size = size
	await wait_process_frames(3)
	var k: float = size.y / 1080.0
	# 港内命令列位置（同 test_a2_item_bag 的 1920 设计值，按窗口缩放）。
	HdMenuLayout.anchor = Rect2(Vector2(1200, 128) * k, Vector2(360, 800) * k)
	UiScale.configure(1.0, 100, Vector2(size))
	var task: Callable = func() -> void: answers.append(await host.choose(_full()))
	task.call()
	await wait_process_frames(4)
	var bag: ItemBagView = host.item_bag
	assert_true(bag.visible, "港内随身物用卡片面板")
	assert_eq(bag._cards.size(), SLOTS, "20 种道具各一张卡")
	var paper: Rect2 = (bag.get_node(^"Paper") as Control).get_global_rect()
	var footer: Rect2 = (bag.get_node(^"Paper/Footer") as Control).get_global_rect()
	_assert_inside(bag, paper, footer, "打开时")
	var last: Button = bag._cards[SLOTS - 1]
	assert_false(_shown(last, paper, footer), "满槽时最后一张起初在后面的页上")
	var pager: RivetPager = bag.get_node_or_null(^"Paper/RivetPager") as RivetPager
	assert_not_null(pager, "卡格放不下时有翻页铆扣")
	if pager == null:
		return
	assert_true(pager.down.visible and not pager.down.disabled, "下沿铆扣可点")
	# 纸框放得下两行卡（1920 设计值 446 像素可视、行距 196），各档每页都是两行。
	assert_eq(pager.last_shown() - pager.first + 1, 2, "首页露两行")
	_check_gaps(bag, pager, "首页", k)
	# 滚轮：在卡格上滚一格往下走一行。
	var grid_at: Vector2 = bag._cards[0].get_global_rect().get_center()
	await RealInput.wheel(get_tree(), get_viewport(), grid_at, false)
	assert_eq(pager.first, 1, "滚轮往下滚一行")
	_assert_inside(bag, paper, footer, "滚轮之后")
	await RealInput.wheel(get_tree(), get_viewport(), grid_at, true)
	assert_eq(pager.first, 0, "滚轮往上回到首行")
	# PageDown 翻一页、End 到底、Home 回首。
	await _key(KEY_PAGEDOWN)
	assert_gt(pager.first, 0, "PageDown 翻页")
	assert_eq(pager.last_shown() - pager.first + 1, 2, "PageDown 之后也露两行")
	_assert_inside(bag, paper, footer, "PageDown 之后")
	_check_gaps(bag, pager, "中间页", k)
	await _key(KEY_END)
	assert_eq(pager.first, pager.last_first(), "End 到最后一页")
	assert_true(_shown(last, paper, footer), "End 之后最后一张露出")
	_check_gaps(bag, pager, "末页", k)
	_assert_rows_whole(bag, pager, paper, footer, "End 之后")
	await _key(KEY_HOME)
	assert_eq(pager.first, 0, "Home 回到首页")
	# 真实点下沿铆扣翻到底，再真实点最后一张。
	var turns: int = 0
	while pager.can_on() and turns < SLOTS:
		await RealInput.click_control(get_tree(), pager.down)
		await wait_process_frames(2)
		turns += 1
	assert_eq(pager.first, pager.last_first(), "点铆扣翻到最后一页")
	_assert_inside(bag, paper, footer, "点铆扣之后")
	assert_true(_shown(last, paper, footer), "最后一张露出")
	await RealInput.press(self, last)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1, "最后一张能点中")
	if answers.size() == 1:
		assert_eq(answers[0].value, SLOTS - 1, "回答最后一个槽")


## 留空：上铆扣贴图下沿到首个露出行的小卡上沿、末个露出行卡名下沿到下铆扣贴图上沿都至少 8 像素（1920 档）。
func _check_gaps(bag: ItemBagView, pager: RivetPager, when: String, k: float) -> void:
	var half: float = FacilityScrollHint.SLOT_SIZE.y * 1.5 * k * 0.5
	var origin: float = pager.get_global_rect().position.y
	var first_card: Button = bag._cards[pager.first * ItemBagView.COLUMNS]
	var top_gap: float = first_card.get_global_rect().position.y - (origin + pager._up_at.y + half)
	assert_gte(top_gap, 8.0 * k, "%s：上铆扣与首行留空 %.1f" % [when, top_gap])
	var cell: Control = bag._cards[pager.last_shown() * ItemBagView.COLUMNS].get_parent_control()
	var caption: Control = cell.get_child(cell.get_child_count() - 1) as Control
	var bottom_gap: float = (origin + pager._down_at.y - half) - caption.get_global_rect().end.y
	assert_gte(bottom_gap, 8.0 * k, "%s：末行与下铆扣留空 %.1f" % [when, bottom_gap])
	assert_almost_eq(top_gap, bottom_gap, 2.0 * k, "%s：上下留空一样" % when)


## 露出的卡都在纸框里、不压底边说明；被裁掉的卡不可见或在可视区外。
func _assert_inside(bag: ItemBagView, paper: Rect2, footer: Rect2, when: String) -> void:
	# 可视区下沿之外的卡不出任何像素：裁切区对齐整像素，没露出的卡与裁切区（再往下留 SEAM 像素）不交叠。
	var clip: Rect2 = (bag.get_node(^"Paper/CardsClip") as Control).get_global_rect()
	assert_eq(clip.position, clip.position.round(), "%s：裁切区起点在整像素上 %s" % [when, clip])
	assert_eq(clip.end, clip.end.round(), "%s：裁切区终点在整像素上 %s" % [when, clip])
	for card: Button in bag._cards:
		if _shown(card, paper, footer):
			continue
		var cell: Rect2 = card.get_parent_control().get_global_rect()
		var overlap: Rect2 = cell.intersection(clip.grow_side(SIDE_BOTTOM, ItemBagView.SEAM))
		assert_true(
			overlap.size.y <= 0.0 or overlap.size.x <= 0.0,
			"%s：没露出的 %s 不伸进可视区 %s ∩ %s" % [when, card.name, cell, clip]
		)
	for card: Button in bag._cards:
		if not _shown(card, paper, footer):
			continue
		var area: Rect2 = card.get_parent_control().get_global_rect()
		assert_true(paper.encloses(area), "%s：%s 在纸框里 %s ⊄ %s" % [when, card.name, area, paper])
		assert_lte(area.end.y, footer.position.y + 0.5, "%s：%s 不压底边说明" % [when, card.name])


## 停靠的几行整行露出：每张卡都完整在裁切区里（不切上沿、下沿）。
func _assert_rows_whole(
	bag: ItemBagView, pager: RivetPager, paper: Rect2, footer: Rect2, when: String
) -> void:
	for at: int in bag._cards.size():
		var row: int = floori(float(at) / ItemBagView.COLUMNS)
		if row >= pager.first and row <= pager.last_shown():
			assert_true(_shown(bag._cards[at], paper, footer), "%s：第 %d 张整张露出" % [when, at])


## 卡（连卡下名字）在可视区里能看到、点得到。
func _shown(card: Button, paper: Rect2, footer: Rect2) -> bool:
	if not card.is_visible_in_tree():
		return false
	var clip: Control = card.get_parent_control()
	while clip != null and not clip.clip_contents:
		clip = clip.get_parent_control()
	var area: Rect2 = card.get_global_rect()
	if clip != null:
		return clip.get_global_rect().encloses(area)
	return area.intersects(paper) and area.position.y < footer.position.y


## 20 种不同道具填满随身物（同 RCW-0242 构造档：slot_09 填满 20 槽）。
func _full(count: int = SLOTS) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.pick"
	spec.title = TextRef.ui("item.inventory")
	spec.empty_text = TextRef.ui("item.none")
	for slot: int in count:
		spec.options.append(MenuOption.make(slot, TextRef.ui("common.yes")))
		spec.cells.append(
			[TextRef.ui("common.yes"), TextRef.ui("common.no"), TextRef.ui("item.empty")]
		)
		spec.row_metadata.append({"item_id": slot, "slot": slot, "image_selector": 0})
	return spec


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event)
		await get_tree().process_frame
	await get_tree().process_frame
