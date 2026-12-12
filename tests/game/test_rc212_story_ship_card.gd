# 验收：无（RC-212，RC26：剧情领船——奥托“二百五”、若昂“海卢梅思二世”——对白结束回到街道没有得船大事卡）
# 真实 main 与真实事件：剧情领船走 FleetService.reserve_gift → activate_gift（剧情原生指令同一入口），
# core 发 fleet.ship_acquired（source=story），main 收到后弹得船大事卡，标题“获得新船”，船名、船图键与俘获卡同款。
# 造船厂买船（source=shipyard）另有成交卡，不出大事卡。
extends UiWalkTest

const SHIP_TYPE: int = 1


func test_story_gift_ship_pops_major_card() -> void:
	if not ready_to_walk():
		return
	var cards: MajorCards = main.major_cards
	var before: int = _count(cards)
	var fleet: FleetService = session.ctx.services.fleet
	var uid: int = fleet.reserve_gift(SHIP_TYPE)
	assert_gte(uid, 0, "预留剧情船")
	assert_true(fleet.activate_gift("二百五"), "剧情领船")
	await get_tree().process_frame
	assert_eq(_count(cards), before + 1, "剧情领船出一张大事卡")
	var card: Dictionary = _last(cards)
	assert_eq(str(card.get("headline", "")), "获得新船", "标题写获得新船")
	assert_eq(str(card.get("kind", "")), "frame", "沿用得船插画卡样式")
	assert_string_contains(str(card.get("name", "")), "二百五", "写船名")
	var key: StringName = session.ctx.data.key_of(&"ship_types", SHIP_TYPE)
	assert_eq(str(card.get("picture", "")), String(key) + ":card", "船图键同俘获卡")
	var shipyard: int = fleet.acquire_ship(SHIP_TYPE, &"shipyard")
	assert_gte(shipyard, 0)
	await get_tree().process_frame
	assert_eq(_count(cards), before + 1, "造船厂买船不出大事卡")


func _count(cards: MajorCards) -> int:
	return cards._queue.size() + (0 if cards.showing.is_empty() else 1)


func _last(cards: MajorCards) -> Dictionary:
	return cards._queue.back() if not cards._queue.is_empty() else cards.showing
