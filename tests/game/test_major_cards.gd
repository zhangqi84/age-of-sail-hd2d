# 验收：无（通知卡片甲级大事卡，用户 2026-11-03 定稿“甲 羊皮纸文书”；规格 art_source/ui/hd2d/notice_card/README.md 第〇节）
# 事件拼成大事卡：授爵任命状、海战胜利战报（按场汇总掠夺、俘获、战斗名声）、伙伴加入与俘获敌船插画卡；
# 卡片正中弹出、暂停输入、排队，点击或任意键关闭。只读，不改状态、不取随机。
extends UiWalkTest


func _event(type: StringName, values: Dictionary) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = values
	return event


## 文本服务会在数字与量词之间插 U+2060、把数字与汉字之间的空格换成 U+00A0，比对前还原。
func _plain(value: Variant) -> String:
	var text: String = str(value)
	return text.replace(String.chr(0x2060), "").replace(String.chr(0xA0), " ")


func _join(value: Variant) -> String:
	var segments: Array = value
	var whole: String = ""
	for part: Array in segments:
		var piece: String = part[0]
		whole += piece
	return _plain(whole)


func _reds(value: Variant) -> Array[String]:
	var segments: Array = value
	var result: Array[String] = []
	for part: Array in segments:
		var red: bool = part[1]
		if red:
			var piece: String = part[0]
			result.append(_plain(piece))
	return result


func _field(card: Dictionary, key: String) -> String:
	var value: String = card.get(key, "")
	return _plain(value)


func test_feed_builds_major_cards() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var before: Dictionary = ctx.state.to_dict()
	var label: Callable = main.ui.label
	var feed: MajorFeed = MajorFeed.new()
	var hero_id: int = ctx.state.player.hero_id
	var hero: Person = ctx.state.person(hero_id)
	var decree: Array[Dictionary] = feed.contents(
		ctx, label, _event(&"fame.rank_changed", {"old": 0, "new": 1, "source": &"story"})
	)
	assert_eq(decree.size(), 1)
	assert_eq(_field(decree[0], "headline"), "授爵")
	assert_eq(_field(decree[0], "kind"), "decree")
	var lines: Array = decree[0]["lines"]
	var rank: String = label.call(InformationText.rank_name(ctx.data, hero_id, 1))
	var texts: Array[String] = []
	for line: Array in lines:
		texts.append(_join(line[1]))
	assert_has(texts, _plain(label.call(InformationText.person_name(hero))), "任命状写主角名")
	assert_has(texts, "兹任命")
	assert_has(texts, "为王国" + _plain(rank))
	assert_true(
		(
			feed
			. contents(
				ctx, label, _event(&"fame.rank_changed", {"old": 2, "new": 0, "source": &"combat"})
			)
			. is_empty()
		),
		"降爵不出大事卡"
	)
	var partner: Person = null
	for person: Person in ctx.state.persons:
		if person.id != hero_id:
			partner = person
			break
	var joined: Array[Dictionary] = feed.contents(
		ctx, label, _event(&"fleet.person_joined", {"id": partner.id, "source": "pub"})
	)
	assert_eq(_field(joined[0], "headline"), "伙伴加入")
	assert_true(_field(joined[0], "picture").ends_with(":bust"), _field(joined[0], "picture"))
	var stats: Array = joined[0]["lines"][0]
	assert_eq(
		_join(stats),
		"航海 %d  ·  战斗 %d  ·  剑术 %d" % [partner.nav_level, partner.battle_level, partner.swordplay]
	)
	assert_eq(_join(joined[0]["lines"][1]), "已加入舰队")
	assert_eq(ctx.state.to_dict(), before, "取数不改状态")


func test_battle_report_collects_the_whole_battle() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var label: Callable = main.ui.label
	var feed: MajorFeed = MajorFeed.new()
	# 开局在港时舰队记录里还没有船：把一艘船编进主角舰队第 1 位，当作刚俘获的船。
	var captured: FleetShip = FleetShip.new()
	captured.ship_link = "ship"
	captured.ship_uid = ctx.state.ships[0].uid
	captured.activity = 1
	captured.max_durability = 180
	captured.cannons = 24
	ctx.state.player_fleet().ships.append(captured)
	var uid: int = captured.ship_uid
	var fame: Dictionary = {"kind": &"piracy", "delta": 80, "value": 380, "source": &"combat"}
	var steps: Array[GameEvent] = [
		_event(&"combat.started", {"attacker": 0, "defender": 1}),
		_event(&"combat.loot", {"item_id": -1, "money": 21500}),
		_event(&"world.fame_changed", fame),
		_event(&"fleet.ship_acquired", {"ship_uid": uid, "type_id": 0, "source": &"capture"}),
	]
	for step: GameEvent in steps:
		assert_true(feed.contents(ctx, label, step).is_empty(), "战斗中途不弹：%s" % step.type)
	var ended: Dictionary = {"outcome": "victory", "sunk": 2, "captured": 1, "result_code": 0}
	var cards: Array[Dictionary] = feed.contents(ctx, label, _event(&"combat.ended", ended))
	assert_eq(cards.size(), 2, "战报在前，俘获敌船卡在后")
	assert_eq(_field(cards[0], "headline"), "海战胜利")
	var rows: Array = cards[0]["rows"]
	var names: Array[String] = []
	for row: Array in rows:
		var name: String = row[0]
		names.append(name)
	assert_eq(names, ["击沉", "俘获", "战利品", "名声"] as Array[String])
	assert_eq(_join(rows[0][1]), "敌船 2 艘")
	assert_eq(_reds(rows[2][1]), [_plain(label.call(DisplayFormat.purse(21500)))] as Array[String])
	assert_eq(_join(rows[3][1]), "海盗名声 +80")
	assert_eq(_field(cards[1], "headline"), "俘获敌船")
	assert_true(_field(cards[1], "picture").ends_with(":card"), _field(cards[1], "picture"))
	assert_eq(
		_field(cards[1], "picture_tall"),
		_field(cards[1], "picture") + "_v",
		"竖版船卡键：<船型键>:card_v，有就优先用"
	)
	var crew: int = ctx.state.ships[0].crew_capacity
	assert_eq(_join(cards[1]["lines"][0]), "耐久 180  ·  水手上限 %d  ·  火炮 24" % crew)
	assert_eq(_join(cards[1]["lines"][1]), "已编入舰队（第 1 艘）")
	var lost: Array[Dictionary] = [] as Array[Dictionary]
	feed.contents(ctx, label, _event(&"combat.started", {}))
	feed.contents(ctx, label, _event(&"combat.loot", {"item_id": -1, "money": 500}))
	lost = feed.contents(ctx, label, _event(&"combat.ended", {"outcome": "defeat"}))
	assert_true(lost.is_empty(), "不是胜利不出战报")
	var outside: Array[Dictionary] = feed.contents(
		ctx, label, _event(&"fleet.ship_acquired", {"ship_uid": uid, "source": &"capture"})
	)
	assert_eq(outside.size(), 1, "战斗外得到的俘获船立即出卡")
	assert_true(
		(
			feed
			. contents(
				ctx, label, _event(&"fleet.ship_acquired", {"ship_uid": uid, "source": &"shipyard"})
			)
			. is_empty()
		),
		"买船不出大事卡"
	)
	# 战前就结束（被袭三选在海上选，A2 海上 12）：没切进海战、只有 combat.ended。
	var bare: Dictionary = {"outcome": "victory", "sunk": 0, "captured": 0, "result_code": 2}
	assert_true(
		feed.contents(ctx, label, _event(&"combat.ended", bare)).is_empty(),
		"只有 ended 没有 started、又没有可列的行时不出空战报"
	)
	feed.contents(ctx, label, _event(&"combat.loot", {"item_id": -1, "money": 800}))
	var yielded: Array[Dictionary] = feed.contents(ctx, label, _event(&"combat.ended", bare))
	assert_eq(yielded.size(), 1, "对方战前认输但有战利品时照出战报")


func test_cards_queue_pause_and_dismiss() -> void:
	var cards: MajorCards = MajorCards.new()
	cards.time_scale = 0.0
	var paused: Array[bool] = []
	cards.pause = func(value: bool) -> void: paused.append(value)
	var waiting: Array[bool] = [true]
	cards.blocked = func() -> bool: return waiting[0]
	add_child_autofree(cards)
	var first: Dictionary = {"kind": "decree", "headline": "授爵", "title": "任 命 状", "lines": []}
	var second: Dictionary = {"kind": "report", "headline": "海战胜利", "title": "", "rows": []}
	cards.push(first)
	cards.push(second)
	assert_true(cards.showing.is_empty(), "对话、菜单在场时先等")
	waiting[0] = false
	await get_tree().process_frame
	assert_eq(cards.showing, first)
	assert_eq(cards.pending(), 1)
	assert_true(cards.overlay.visible)
	assert_eq(paused, [true] as Array[bool], "弹出时暂停")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	cards._input(key)
	assert_eq(cards.showing, second, "任意键关闭，接着弹下一张")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	cards._overlay_input(click)
	assert_true(cards.showing.is_empty())
	assert_false(cards.overlay.visible)
	assert_eq(paused, [true, false, true, false] as Array[bool], "每张关闭时恢复")


func test_card_sizes_follow_art_ratio() -> void:
	for kind: String in ["decree", "report"]:
		var size: Vector2 = MajorCardPainter.card_size(kind, 1.0)
		var spec: Dictionary = MajorCardPainter.KINDS[kind]
		var source: Vector2 = spec["source"]
		assert_almost_eq(size.x / size.y, source.x / source.y, 0.001, kind)
	assert_eq(MajorCardPainter.card_size("decree", 1.0).y, 820.0)
	# 插画卡（用户 11-03）：竖长卡约 525×800，插画窗拉高到 500，文字区压到正好放下内容。
	var frame: Vector2 = MajorCardPainter.card_size("frame", 1.0)
	assert_eq(frame.x, MajorCardPainter.FRAME_WIDTH)
	assert_between(frame.y, 780.0, 810.0, "插画卡高度")
	assert_almost_eq(MajorCardPainter.card_size("decree", 4.0 / 3.0).y, 820.0 * 4.0 / 3.0, 0.01)


## 剧情换页、接续对话的空档不算空闲：对话、菜单、剧情收起后再等 SETTLE 秒才弹，淡出时不吃按键。
func test_cards_wait_for_settled_screen() -> void:
	var cards: MajorCards = MajorCards.new()
	var waiting: Array[bool] = [true]
	cards.blocked = func() -> bool: return waiting[0]
	add_child_autofree(cards)
	cards.push({"kind": "report", "headline": "海战胜利", "title": "", "rows": []})
	await get_tree().process_frame
	waiting[0] = false
	await get_tree().process_frame
	assert_true(cards.showing.is_empty(), "刚空出来先不弹")
	waiting[0] = true
	await get_tree().process_frame
	waiting[0] = false
	await get_tree().create_timer(MajorCards.SETTLE + 0.2).timeout
	assert_false(cards.showing.is_empty(), "空闲够久才弹")
	cards.dismiss()
	assert_lt(cards._fade, 1.0, "淡出中：_input 直接放行按键，不再吃掉")
	await get_tree().create_timer(MajorCards.FADE_OUT + 0.2).timeout
	assert_true(cards.showing.is_empty(), "淡出后收起")


## 门槛专项（只用鼠标通关）：大事卡在视口里真实左键点一下就关，接着弹下一张。
func test_real_click_dismisses_major_card() -> void:
	var cards: MajorCards = MajorCards.new()
	cards.time_scale = 0.0
	cards.pause = func(_value: bool) -> void: pass
	cards.blocked = func() -> bool: return false
	add_child_autofree(cards)
	cards.push({"kind": "decree", "headline": "授爵", "title": "任 命 状", "lines": []})
	cards.push({"kind": "report", "headline": "海战胜利", "title": "", "rows": []})
	await wait_process_frames(2)
	var first: String = cards.showing.get("headline", "")
	assert_eq(first, "授爵")
	var center: Vector2 = get_viewport().get_visible_rect().get_center()
	await RealInput.click(get_tree(), get_viewport(), center)
	var second: String = cards.showing.get("headline", "")
	assert_eq(second, "海战胜利", "点一下关第一张")
	# 左上角是 GUT 自己的输出面板，点卡外取右下一侧的空处。
	var aside: Vector2 = center + get_viewport().get_visible_rect().size * 0.4
	await RealInput.click(get_tree(), get_viewport(), aside)
	assert_true(cards.showing.is_empty(), "点卡外也关")
	assert_false(cards.overlay.visible)


## RCW-0275：剧情内 activate_gift 后继续改写耐久与火炮（如巴克斯 80/0 → 100/70），事件结束及展示前均按实船取数；
## 读档中断时丢弃未出卡的暂存船号，不串档弹出。
func test_story_ship_card_waits_for_event_and_refreshes_final_stats() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var label: Callable = main.ui.label
	var feed: MajorFeed = MajorFeed.new()
	var desc: FleetShip = FleetShip.new()
	desc.ship_link = "ship"
	desc.ship_uid = ctx.state.ships[0].uid
	desc.activity = 1
	desc.max_durability = 80
	desc.cannons = 0
	ctx.state.player_fleet().ships.append(desc)
	var uid: int = desc.ship_uid
	assert_true(
		feed.contents(ctx, label, _event(&"story.event_started", {"entry": "snr3"})).is_empty()
	)
	assert_true(
		(
			feed
			. contents(
				ctx, label, _event(&"fleet.ship_acquired", {"ship_uid": uid, "source": &"story"})
			)
			. is_empty()
		),
		"剧情事件中途暂存，不提前快照旧 80/0"
	)
	desc.max_durability = 100
	desc.cannons = 70
	var produced: Array[Dictionary] = feed.contents(
		ctx, label, _event(&"story.event_finished", {"entry": "snr3", "kind": FlowResult.Kind.OK})
	)
	assert_eq(produced.size(), 1, "事件结束出得船卡")
	var crew: int = ctx.state.ships[0].crew_capacity
	assert_eq(_join(produced[0]["lines"][0]), "耐久 100  ·  水手上限 %d  ·  火炮 70" % crew)
	# 展示前再次改船（模拟连续链式事件）时，MajorCards.prepare 刷新到最新值。
	desc.max_durability = 120
	desc.cannons = 80
	var cards: MajorCards = MajorCards.new()
	cards.time_scale = 0.0
	cards.pause = func(_v: bool) -> void: pass
	cards.blocked = func() -> bool: return false
	cards.prepare = func(card: Dictionary) -> Dictionary: return feed.refresh(ctx, label, card)
	add_child_autofree(cards)
	cards.push(produced[0])
	await wait_process_frames(1)
	assert_eq(_join(cards.showing["lines"][0]), "耐久 120  ·  水手上限 %d  ·  火炮 80" % crew)
	# 读档中断事件时清掉暂存，不出旧档得船卡。
	feed.contents(ctx, label, _event(&"story.event_started", {"entry": "snr3"}))
	feed.contents(ctx, label, _event(&"fleet.ship_acquired", {"ship_uid": uid, "source": &"story"}))
	var aborted: Array[Dictionary] = feed.contents(
		ctx,
		label,
		_event(&"story.event_finished", {"entry": "snr3", "kind": FlowResult.Kind.LOAD_REQUESTED})
	)
	assert_true(aborted.is_empty(), "读档中断丢弃暂存剧情船")
	# 剧情 choose 中途直接读档（不发 story.event_finished）：app.loaded / 回标题须重置深度、清空排队并解除暂停。
	var paused: Array[bool] = [false]
	var blocked: Array[bool] = [false]
	cards.pause = func(v: bool) -> void: paused[0] = v
	cards.blocked = func() -> bool: return blocked[0]
	cards.clear()
	blocked[0] = true
	feed.contents(ctx, label, _event(&"story.event_started", {"entry": "snr3"}))
	feed.contents(ctx, label, _event(&"fleet.ship_acquired", {"ship_uid": uid, "source": &"story"}))
	feed.contents(ctx, label, _event(&"app.loaded", {"music": true}))
	cards.clear()
	assert_eq(cards.pending(), 0, "读档清空排队旧卡")
	assert_false(paused[0], "读档不遗留暂停")
	assert_true(feed.refresh(ctx, label, produced[0]).is_empty(), "旧会话得船卡经 app.loaded 后被代际标记作废")
	# 深度已归零：新会话一对正常 started/finished 能正常出卡。
	feed.contents(ctx, label, _event(&"story.event_started", {"entry": "snr3"}))
	feed.contents(ctx, label, _event(&"fleet.ship_acquired", {"ship_uid": uid, "source": &"story"}))
	var fresh: Array[Dictionary] = feed.contents(
		ctx, label, _event(&"story.event_finished", {"entry": "snr3", "kind": FlowResult.Kind.OK})
	)
	assert_eq(fresh.size(), 1, "app.loaded 归零深度后新剧情船正常出卡")
	# 回标题（app.phase_changed -> TITLE）同样归零未闭合深度并清空正在展示的卡与暂停。
	blocked[0] = false
	cards.push(fresh[0])
	await wait_process_frames(1)
	assert_true(paused[0], "展示期间暂停")
	feed.contents(ctx, label, _event(&"story.event_started", {"entry": "snr3"}))
	assert_true(
		MajorFeed.resets_session(_event(&"app.phase_changed", {"phase": GameFlow.Phase.TITLE}))
	)
	feed.contents(ctx, label, _event(&"app.phase_changed", {"phase": GameFlow.Phase.TITLE}))
	cards.clear()
	assert_true(cards.showing.is_empty(), "回标题收起旧卡")
	assert_false(paused[0], "回标题释放暂停")
	# 船已不在编队（无 FleetShip 描述）时 refresh 保留原卡，不覆写为 0/0。
	ctx.state.player_fleet().ships.erase(desc)
	var kept: Dictionary = feed.refresh(ctx, label, fresh[0])
	assert_true(kept.is_empty(), "回标题代际递增后旧卡作废")
	var current_card: Dictionary = feed._story_ship(ctx, label, uid)
	current_card["lines"] = fresh[0]["lines"]
	assert_eq(
		_join(feed.refresh(ctx, label, current_card)["lines"][0]),
		_join(fresh[0]["lines"][0]),
		"缺少编队描述时保留原卡数值不退化为 0/0"
	)
