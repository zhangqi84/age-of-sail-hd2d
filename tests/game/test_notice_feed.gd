# 验收：无（通知卡片乙级短讯，用户 2026-11-03 定稿“甲 羊皮纸短笺”；事件 docs/architecture/notice-events.md）
# 事件拼成短讯：升级、名声、战利品（按场汇总）、同盟港、报告报酬、手动存档、补给耗尽；
# 队列最多叠 3 张，再多挂“另有 N 条”；自动存档是右下角的缩小短讯。只读，不改状态、不取随机。
extends UiWalkTest


func _event(type: StringName, data: Dictionary) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = data
	return event


func _detail(card: Dictionary) -> String:
	var whole: String = ""
	for part: Array in card.get("detail", []):
		var piece: String = part[0]
		whole += piece
	return _plain(whole)


## 文本服务会在数字与量词之间插 U+2060、把数字与汉字之间的空格换成 U+00A0，比对前还原。
func _plain(text: String) -> String:
	return text.replace(String.chr(0x2060), "").replace(String.chr(0xA0), " ")


func _title(card: Dictionary) -> String:
	return _field(card, "title")


func _field(card: Dictionary, key: String) -> String:
	var value: String = card.get(key, "")
	return value


func _red(card: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for part: Array in card.get("detail", []):
		var red: bool = part[1]
		if red:
			var piece: String = part[0]
			result.append(piece)
	return result


func test_feed_builds_cards_from_events() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var before: Dictionary = ctx.state.to_dict()
	var label: Callable = main.ui.label
	var feed: NoticeFeed = NoticeFeed.new()
	var hero: int = ctx.state.player.hero_id
	var level: Dictionary = feed.content(
		ctx,
		label,
		_event(
			&"fleet.level_up",
			{"id": hero, "kind": &"navigation", "level": 12, "abilities": {&"seamanship": 2}}
		)
	)
	assert_eq(_title(level), "航海等级提升")
	assert_eq(_field(level, "seal"), "notice.seal.level_navigation")
	assert_eq(_red(level), ["12", "+2"] as Array[String], "等级与能力增量标红")
	assert_true(_detail(level).contains("航海术"), _detail(level))
	var fame: Dictionary = feed.content(
		ctx, label, _event(&"world.fame_changed", {"kind": &"trade", "delta": 120, "value": 1860})
	)
	assert_eq(_title(fame), "名声提升")
	assert_eq(_detail(fame), "交易名声 +120（共 1,860）")
	var still: Dictionary = feed.content(
		ctx, label, _event(&"world.fame_changed", {"kind": &"trade", "delta": 0, "value": 5})
	)
	assert_true(still.is_empty(), "名声没变不出卡")
	assert_true(
		(
			feed
			. content(ctx, label, _event(&"combat.loot", {"item_id": -1, "money": 21500}))
			. is_empty()
		),
		"战利品先攒着"
	)
	var loot: Dictionary = feed.content(ctx, label, _event(&"combat.ended", {"outcome": "night"}))
	assert_eq(_title(loot), "获得战利品")
	assert_eq(_red(loot), [main.ui.label(DisplayFormat.purse(21500))] as Array[String])
	var empty: Dictionary = feed.content(ctx, label, _event(&"combat.ended", {}))
	assert_true(empty.is_empty(), "没掠到东西不出卡")
	feed.content(ctx, label, _event(&"combat.loot", {"item_id": -1, "money": 900}))
	var battle_fame: Dictionary = {
		"kind": &"piracy", "delta": 80, "value": 380, "source": &"combat"
	}
	assert_true(feed.content(ctx, label, _event(&"world.fame_changed", battle_fame)).is_empty())
	var won: Dictionary = feed.content(ctx, label, _event(&"combat.ended", {"outcome": "victory"}))
	assert_true(won.is_empty(), "海战胜利的战利品与名声让给甲级战报")
	assert_true(feed.content(ctx, label, _event(&"combat.ended", {})).is_empty(), "胜利时缓冲已清")
	var report: Dictionary = feed.content(
		ctx,
		label,
		_event(&"world.report_rewarded", {"kind": &"chart", "site_id": -1, "money": 800})
	)
	assert_eq(_title(report), "测绘报告，获得报酬")
	assert_true(_detail(report).begins_with("制图学者付给"), _detail(report))
	var manual: Dictionary = feed.content(
		ctx,
		label,
		_event(&"persist.saved", {"slot": SaveStore.SLOTS[2], "kind": "manual", "auto": false})
	)
	assert_eq(_title(manual), "已存档")
	assert_true(_detail(manual).begins_with("存档 3 · "), _detail(manual))
	var auto: Dictionary = feed.content(
		ctx, label, _event(&"persist.saved", {"slot": "auto_1", "kind": "auto", "auto": true})
	)
	assert_true(auto.is_empty(), "自动存档走右下角小卡")
	var low: Dictionary = feed.content(
		ctx, label, _event(&"fleet.supplies_low", {"kind": &"water", "days": 2, "empty": false})
	)
	assert_eq(_plain(_title(low)), "淡水只够 2 天", "不足：出一张红边告急短笺（A2 海上 04）")
	assert_eq(_detail(low), "尽快靠港补给")
	var low_alert: bool = low["alert"]
	assert_true(low_alert, "红边")
	var dry: Dictionary = feed.content(
		ctx, label, _event(&"fleet.supplies_low", {"kind": &"water", "days": 0, "empty": true})
	)
	assert_eq(_title(dry), "淡水耗尽")
	var alert: bool = dry["alert"]
	assert_true(alert, "红边")
	assert_eq(_red(dry), ["减员"] as Array[String])
	assert_eq(ctx.state.to_dict(), before, "只读")


func test_port_card_only_for_own_nation() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var label: Callable = main.ui.label
	var feed: NoticeFeed = NoticeFeed.new()
	var own: int = NationDomain.hero_nation(ctx.state)
	var other: int = (own + 1) % 6
	var port: int = ctx.state.world.current_port_id if ctx.state.world.current_port_id >= 0 else 0
	var ally: Dictionary = feed.content(
		ctx,
		label,
		_event(
			&"world.port_owner_changed",
			{"port": port, "nation": own, "previous": other, "ally": true}
		)
	)
	assert_eq(_title(ally), "同盟港增加")
	assert_eq(_red(ally), [main.ui.label(InvestigationText.nation(own))] as Array[String])
	assert_true(_detail(ally).ends_with("同盟港"), _detail(ally))
	var third: int = (own + 2) % 6
	var elsewhere: Dictionary = feed.content(
		ctx,
		label,
		_event(
			&"world.port_owner_changed",
			{"port": port, "nation": third, "previous": other, "ally": false}
		)
	)
	assert_true(elsewhere.is_empty(), "别国之间易手不出卡")


func test_queue_stacks_three_and_counts_the_rest() -> void:
	if not ready_to_walk():
		return
	var cards: NoticeCards = main.notice_cards
	cards.time_scale = 0.0
	for index: int in 5:
		var note: Dictionary = NoteCardPainter.make("第%d张" % index, [["说明", false]], "fame")
		note.erase("merge")
		cards.push(note)
	await get_tree().process_frame
	assert_eq(cards.showing().size(), NoticeCards.MAX_VISIBLE, "最多叠 3 张")
	assert_eq(cards.pending(), 2)
	assert_true(cards.more.visible, "挂“另有 N 条”")
	var tag: String = cards.more_text.call(cards.pending())
	assert_eq(_plain(tag), "另有 2 条")
	var tops: Array[float] = []
	for slot: NoticeCards.Slot in cards.slots:
		tops.append(slot.card.position.y)
	assert_true(tops[0] < tops[1] and tops[1] < tops[2], "自上而下")
	var newest: String = cards.showing()[0]["title"]
	assert_eq(newest, "第2张", "新卡在最上")
	assert_eq(cards.slots[1].card.modulate, Color(0.86, 0.86, 0.86), "旧卡压暗")
	var third: Rect2 = cards.slots[2].card.get_global_rect()
	assert_gt(cards.more.get_global_rect().position.y, third.end.y, "小签挂在最后一张下面")
	cards.dismiss()
	await get_tree().process_frame
	var titles: Array = cards.showing().map(func(c: Dictionary) -> String: return c["title"])
	assert_eq(titles, ["第3张", "第2张", "第1张"], "收起最下面一张，排队的补到最上")
	assert_eq(cards.slots[0].card.position.y, tops[0], "新补进的在第一位")
	for index: int in 4:
		cards.dismiss()
	await get_tree().process_frame
	assert_true(cards.showing().is_empty())
	assert_false(cards.more.visible)
	cards.time_scale = 1.0


func test_same_kind_within_a_second_merges() -> void:
	if not ready_to_walk():
		return
	var cards: NoticeCards = main.notice_cards
	cards.time_scale = 0.0
	cards.push(NoteCardPainter.make("航海等级提升", [["航海 Lv 11", false]], "level_navigation"))
	cards.push(NoteCardPainter.make("航海等级提升", [["航海 Lv 12", false]], "level_navigation"))
	await get_tree().process_frame
	assert_eq(cards.showing().size(), 1, "1 秒内同类合并成一张")
	var detail: Array = cards.showing()[0]["detail"]
	var last: String = detail[0][0]
	assert_eq(last, "航海 Lv 12", "细节写最终值")
	cards.dismiss()
	await get_tree().process_frame
	cards.time_scale = 1.0


func test_autosave_shows_small_save_card() -> void:
	if not ready_to_walk():
		return
	var card: Dictionary = NoticeFeed.autosaved(session.ctx, main.ui.label)
	assert_eq(_title(card), "已自动存档")
	var painter: NoteCardPainter = card["painter"]
	var full: NoteCardPainter = NoteCardPainter.new()
	assert_lt(painter.card_size(1.0).x, full.card_size(1.0).x, "缩小的一张")


## A3 码-01：伙伴留港离队出短讯“离开了船队／{名}”。
func test_person_left_card_names_the_mate() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var label: Callable = main.ui.label
	var feed: NoticeFeed = NoticeFeed.new()
	var hero: int = ctx.state.player.hero_id
	var card: Dictionary = feed.content(ctx, label, _event(&"fleet.person_left", {"id": hero}))
	var title: String = label.call(TextRef.ui("notice.person_left"))
	assert_eq(_title(card), title)
	var name: String = label.call(InformationText.person_name(ctx.state.person(hero)))
	assert_eq(_detail(card), _plain(name))
	assert_true(feed.content(ctx, label, _event(&"fleet.person_left", {"id": -5})).is_empty())


## A3 码-05：船坞寄存、取回写一行船名，交换写寄存、取回两行。
func test_moored_cards_name_the_ships() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var label: Callable = main.ui.label
	var feed: NoticeFeed = NoticeFeed.new()
	var store: Dictionary = feed.content(
		ctx, label, _event(&"fleet.ship_moored", {"action": 0, "name": "白鸥号", "other": ""})
	)
	var store_title: String = label.call(TextRef.ui("notice.moor.store"))
	assert_eq(_title(store), store_title)
	assert_eq(_detail(store), "白鸥号")
	var swap: Dictionary = feed.content(
		ctx, label, _event(&"fleet.ship_moored", {"action": 2, "name": "白鸥号", "other": "信天翁号"})
	)
	var exchange_title: String = label.call(TextRef.ui("notice.moor.exchange"))
	assert_eq(_title(swap), exchange_title)
	var rows: Array = swap.get("detail", [])
	assert_eq(rows.size(), 2, "交换写两行")
	var stored: String = label.call(TextRef.ui("notice.moor.stored_row", ["白鸥号"]))
	var taken: String = label.call(TextRef.ui("notice.moor.taken_row", ["信天翁号"]))
	assert_eq(_detail(swap), _plain(stored + taken))
	var bad: Dictionary = feed.content(ctx, label, _event(&"fleet.ship_moored", {"action": 7}))
	assert_true(bad.is_empty())


## A3 酒-14：离桌短讯写赢或输多少（钱包格式）。
func test_gamble_card_shows_net() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var label: Callable = main.ui.label
	var feed: NoticeFeed = NoticeFeed.new()
	var won: Dictionary = feed.content(ctx, label, _event(&"economy.gamble_settled", {"net": 700}))
	var title: String = label.call(TextRef.ui("notice.gamble.title"))
	assert_eq(_title(won), title)
	var won_line: String = label.call(TextRef.ui("notice.gamble.won", [DisplayFormat.purse(700)]))
	assert_eq(_detail(won), _plain(won_line))
	var lost: Dictionary = feed.content(
		ctx, label, _event(&"economy.gamble_settled", {"net": -900})
	)
	var lost_line: String = label.call(TextRef.ui("notice.gamble.lost", [DisplayFormat.purse(900)]))
	assert_eq(_detail(lost), _plain(lost_line), "输钱写正数金额")
	assert_true(feed.content(ctx, label, _event(&"economy.gamble_settled", {"net": 0})).is_empty())


## A3 舰-06（分镜）：酬金成交后出短讯“酬金已调整／{名}　月薪 N 金币”。
func test_wage_changed_card_names_person_and_new_wage() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var label: Callable = main.ui.label
	var feed: NoticeFeed = NoticeFeed.new()
	var hero: int = ctx.state.player.hero_id
	ctx.state.party.wages_tens[0] = 32
	var data: Dictionary = {"person_id": hero, "slot": 0}
	var card: Dictionary = feed.content(ctx, label, _event(&"fleet.wage_changed", data))
	var title: String = label.call(TextRef.ui("notice.wage"))
	assert_eq(_title(card), title)
	assert_string_contains(_detail(card), "320", "写新月薪")
	var bad: Dictionary = {"person_id": hero, "slot": -1}
	assert_true(feed.content(ctx, label, _event(&"fleet.wage_changed", bad)).is_empty())
