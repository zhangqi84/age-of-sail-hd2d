# 验收：无（RC-231 跟进，用户 11-05：设施里短讯卡不挡立绘，改到左下，一次一张，避开菜单和对白框）
extends GutTest

const DIALOGUE: Rect2 = Rect2(752, 872, 1152, 184)


func before_each() -> void:
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	await get_tree().process_frame


func after_each() -> void:
	UiScale.configure(1.0, 100)


func _cards(rects: Array[Rect2]) -> NoticeCards:
	var cards: NoticeCards = NoticeCards.new()
	add_child_autofree(cards)
	cards.time_scale = 0.0
	cards.avoid = func() -> Array[Rect2]: return rects
	return cards


func _note(title: String) -> Dictionary:
	var note: Dictionary = NoteCardPainter.make(title, [["说明", false]], "fame")
	note.erase("merge")
	return note


func test_outside_facility_stays_top_right() -> void:
	var empty: Array[Rect2] = []
	var cards: NoticeCards = _cards(empty)
	cards.push(_note("甲"))
	var rect: Rect2 = cards.slots[0].card.get_global_rect()
	var view: Vector2 = cards.get_viewport().get_visible_rect().size
	assert_gt(rect.position.x, view.x * 0.5, "不在设施里仍在右边")


func test_cards_clear_dialogue_box_in_city_and_return_after() -> void:
	var empty: Array[Rect2] = []
	var cards: NoticeCards = _cards(empty)
	var panel: Rect2 = Rect2(20, 400, 1880, 660)
	var shown: Array[Rect2] = [panel]
	cards.box = func() -> Rect2: return shown[0]
	for title: String in ["甲", "乙", "丙"]:
		cards.push(_note(title))
	assert_eq(cards.showing().size(), 3, "一张都不藏")
	for slot: NoticeCards.Slot in cards.slots:
		assert_false(slot.card.get_global_rect().intersects(panel), "不压对白框")
	var first: float = cards.slots[0].card.position.x
	assert_lt(cards.slots[2].card.position.x, first, "放不下的换到左边一列")
	shown[0] = Rect2()
	await wait_process_frames(2)
	assert_eq(cards.slots[2].card.position.x, first, "对白框收起回到一列")


func test_facility_card_sits_bottom_left_one_at_a_time() -> void:
	var rects: Array[Rect2] = [DIALOGUE]
	var cards: NoticeCards = _cards(rects)
	cards.push(_note("甲"))
	cards.push(_note("乙"))
	var rect: Rect2 = cards.slots[0].card.get_global_rect()
	var view: Vector2 = cards.get_viewport().get_visible_rect().size
	assert_lt(rect.position.x, view.x * 0.25, "靠左")
	assert_gt(rect.end.y, view.y * 0.5, "靠下")
	assert_eq(cards.showing().size(), 1, "设施里一次一张")
	assert_eq(cards.pending(), 1)


func test_facility_card_clears_menu_and_dialogue() -> void:
	var view: Vector2 = Vector2(1920, 1080)
	var tall: Rect2 = Rect2(0, 0, 200, view.y)
	var wide: Rect2 = Rect2(0, view.y - 300, view.x, 300)
	var rects: Array[Rect2] = [wide, tall]
	var cards: NoticeCards = _cards(rects)
	cards.push(_note("甲"))
	var rect: Rect2 = cards.slots[0].card.get_global_rect()
	assert_false(rect.intersects(tall), "不压菜单")
	assert_false(rect.intersects(wide), "不压对白框")


## 主导 11-16：获得道具短讯同其他短讯停左下（不另设右下），左下有“收起”提示条时叠在它上方、不重叠。
func test_item_slip_sits_bottom_left_above_hint_bar() -> void:
	var hint: Rect2 = Rect2(30, 1000, 200, 50)
	var rects: Array[Rect2] = [Rect2(DIALOGUE.position, Vector2.ZERO), Rect2(), hint]
	var cards: NoticeCards = _cards(rects)
	var icons: Array[StringName] = []
	cards.push(ItemSlipPainter.make("获得 免税证", icons))
	var rect: Rect2 = cards.slots[0].card.get_global_rect()
	var view: Vector2 = cards.get_viewport().get_visible_rect().size
	assert_lt(rect.position.x, view.x * 0.5, "左下")
	assert_false(rect.intersects(hint), "不压提示条")
	assert_lt(rect.end.y, hint.position.y + 0.5, "叠在提示条上方")


## A3 酒-10（主导 11-19）：酒馆用标准右侧窄框，提示条在左下角；进门费短讯走统一短讯位，
## 叠在提示条上方，不压对白框。
func test_fee_slip_stacks_above_bottom_left_hint_bar() -> void:
	var talk: Rect2 = Rect2(752, 872, 1152, 184)
	var hint: Rect2 = Rect2(30, 1004, 560, 52)
	var rects: Array[Rect2] = [talk, Rect2(), hint]
	var cards: NoticeCards = _cards(rects)
	var icons: Array[StringName] = [&"ui:hd2d.icon.status.gold"]
	var slip: Dictionary = ItemSlipPainter.make("进门费 10 金币", icons)
	slip["merge"] = "fee"
	cards.push(slip)
	var rect: Rect2 = cards.slots[0].card.get_global_rect()
	assert_false(rect.intersects(hint), "不压提示条")
	assert_false(rect.intersects(talk), "不压对白框")
	assert_lt(rect.end.y, hint.position.y + 0.5, "叠在提示条上方")


# 主导 11-19（A3 酒-11）：居中发现物卡亮着时整叠短讯藏起，卡收起后回来。
func test_cards_hide_while_covered() -> void:
	var empty: Array[Rect2] = [Rect2(0, 0, 10, 10)]
	var cards: NoticeCards = _cards(empty)
	var cover: Array[bool] = [true]
	cards.covered = func() -> bool: return cover[0]
	cards.push(_note("进门费"))
	await wait_process_frames(1)
	assert_false(cards.visible, "看卡时藏起")
	cover[0] = false
	await wait_process_frames(1)
	assert_true(cards.visible, "卡收起后回来")
	assert_eq(cards.slots.size(), 1, "短讯没被丢掉")


# 主导 11-19：排队的短讯被挡着、画面上一张卡都没有时，不挂“另有 N 条”小签。
func test_more_tag_hides_without_cards_on_screen() -> void:
	var empty: Array[Rect2] = [Rect2(0, 0, 10, 10)]
	var cards: NoticeCards = _cards(empty)
	var block: Array[bool] = [true]
	cards.blocked = func() -> bool: return block[0]
	cards.push(_note("甲"))
	await wait_process_frames(1)
	assert_eq(cards.slots.size(), 0, "被挡着先排队")
	assert_false(cards.more.visible, "没有卡时不挂小签")
	block[0] = false
	await wait_process_frames(1)
	assert_eq(cards.slots.size(), 1)


## 门槛专项（只用鼠标通关）：短讯卡真实左键点卡面即收起。
func test_real_click_dismisses_notice_card() -> void:
	var empty: Array[Rect2] = []
	var cards: NoticeCards = _cards(empty)
	cards.push(_note("甲"))
	await wait_process_frames(2)
	assert_eq(cards.showing().size(), 1)
	var card: Control = cards.slots[0].card
	assert_true(await RealInput.click_control(get_tree(), card), "点得到卡面")
	await wait_process_frames(2)
	assert_eq(cards.showing().size(), 0, "点一下收起")
