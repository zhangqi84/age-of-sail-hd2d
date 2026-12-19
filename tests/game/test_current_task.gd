# 验收：无（11-02 审计 B1，现代化改进，用户批准：当前委托面板与委托卡片，卡片甲稿用户 2026-11-03 定）
# 读法照 docs/research/public-task-targets.md 第 4 节：目的港、目标、期限（v24 − 当前戳）；没有数据的行整行不写。
# 卡片：接下委托、拿到报酬的完成各出一张，排队依次出，对话在场时先等；只读，不改状态、不取随机。
extends UiWalkTest


func before_each() -> void:
	await super.before_each()
	# 保留数据包的原文与实体名称，叠加本分支新增的界面文案。
	if main != null:
		main.ui.text_service._load_directory("res://content/text/ui", true)


func _phase(mode: int, section: int = 0) -> void:
	session.ctx.state.story.public_phase = (section << 8) | mode


func _bank() -> StoryVars:
	return StoryVars.new(session.ctx.state.story, "public")


func _stamp() -> int:
	var clock: Calendar = session.ctx.state.calendar
	return (clock.year_offset * 12 + clock.month) * 30 + clock.day


func _clear() -> void:
	_phase(0)
	for slot: int in [16, 17, 18, 19, 24]:
		_bank().write("v%d" % slot, 0)


func test_projection_follows_lookup_table() -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	var before: Dictionary = state.to_dict()
	_phase(0)
	assert_eq(TaskRules.current(state), {"mode": 0, "section": 0}, "没有委托")
	var bank: StoryVars = _bank()
	bank.write("v16", 4)
	bank.write("v17", 9)
	bank.write("v18", 12)
	bank.write("v19", 30)
	bank.write("v24", _stamp() + 17)
	_phase(1)
	var carry: Dictionary = TaskRules.current(state)
	var carry_port: int = carry["port"]
	assert_eq(carry_port, 9, "运货目的港读 v17")
	assert_eq([carry["goods"], carry["quantity"]], [12, 30], "商品 v18 × 数量 v19")
	assert_false(carry.has("days"), "运货第 0 节读不到期限")
	_phase(1, 1)
	var days_left: int = TaskRules.current(state)["days"]
	assert_eq(days_left, 17, "第 1 节起剩余天数 = v24 − 当前戳")
	_phase(4)
	var pirates: Dictionary = TaskRules.current(state)
	assert_eq([pirates["port"], pirates["pirates"], pirates["days"]], [4, 30, 17], "剿海盗回 v16 报告")
	bank.write("v24", _stamp() - 1)
	_phase(3)
	var overdue: int = TaskRules.current(state)["days"]
	assert_eq(overdue, -1, "逾期为负")
	_phase(5)
	var debt_port: int = TaskRules.current(state)["port"]
	assert_eq(debt_port, TaskRules.DEBT_PORT, "讨债固定 13 号港")
	bank.write("v16", 255)
	bank.write("v17", 80)
	bank.write("v18", 92)
	_phase(11)
	var treasure: Dictionary = TaskRules.current(state)
	assert_false(treasure.has("clue_port"), "线索港未抽（255）不给")
	assert_eq([treasure["person"], treasure["treasure"]], [80, 92])
	var home: bool = treasure["home"]
	assert_true(home, "王宫委托回母港王宫")
	_phase(12)
	bank.write("v18", 7)
	var enemy: Array[Array] = CurrentTaskText.rows(session.ctx, TaskRules.current(state))
	assert_eq(enemy.size(), 1, "敌国 7 表示没有：只剩母港王宫一行")
	_clear()
	assert_eq(state.to_dict(), before, "只读")


func test_goods_not_named_before_they_are_set() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	_clear()
	var bank: StoryVars = _bank()
	bank.write("v16", 0)
	bank.write("v17", 1)
	bank.write("v18", 0)
	bank.write("v19", 0)
	var pickup: TextRef = TaskUi.port(ctx, TaskNativeFlow.original(ctx, "port", 0))
	var home: TextRef = TaskUi.port(ctx, ctx.state.player_fleet().home_port_id)
	var cases: Array[Array] = [
		[1, 0, TextRef.ui("task.value.goods_load", [pickup])],
		[2, 0, TextRef.ui("task.value.goods_order", [pickup])],
		[6, 0, TextRef.ui("task.value.goods_grant", [home])],
		[6, 1, TextRef.ui("task.value.goods_grant", [home])],
	]
	for item: Array in cases:
		var mode: int = item[0]
		var section: int = item[1]
		var expected: TextRef = item[2]
		_phase(mode, section)
		var row: Array = CurrentTaskText.rows(ctx, TaskRules.current(ctx.state))[0]
		var shown: TextRef = row[1]
		assert_eq(main.ui.label(shown), main.ui.label(expected), "mode %d 第 %d 节" % [mode, section])
		assert_false(main.ui.label(shown).contains("ui:"), "没有漏键")
	bank.write("v19", 30)
	for item: Array in [[1, 1], [2, 1], [6, 2]]:
		var mode: int = item[0]
		var section: int = item[1]
		_phase(mode, section)
		var row: Array = CurrentTaskText.rows(ctx, TaskRules.current(ctx.state))[0]
		var shown: TextRef = row[1]
		assert_eq(shown.id, &"ui:task.value.goods", "mode %d 第 %d 节写真实货物" % [mode, section])
	_clear()


func test_summary_lists_rows_and_skips_missing() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	_clear()
	assert_eq(main.ui.label(CurrentTaskText.summary(ctx)), "目前没有接下委托。")
	_phase(3)
	_bank().write("v17", 0)
	_bank().write("v24", _stamp() + 20)
	var lines: PackedStringArray = main.ui.label(CurrentTaskText.summary(ctx)).split("\n")
	assert_eq(lines.size(), 3, "种类、目的港、期限：%s" % [lines])
	var kind: String = main.ui.label(TextRef.ui("story.task_offer", [3]))
	assert_eq(lines[0], "当前委托：%s" % kind)
	var port: int = TaskNativeFlow.original(ctx, "port", 0)
	assert_eq(lines[1], "目的港：%s" % main.ui.label(TaskUi.port(ctx, port)))
	var days: TextRef = TextRef.ui("task.value.days", [20])
	var row: TextRef = TextRef.ui("task.current.row", [TextRef.ui("task.label.days"), days])
	assert_eq(lines[2], main.ui.label(row))
	_bank().write("v16", 0)
	_bank().write("v17", 80)
	_bank().write("v18", 92)
	_phase(11)
	lines = main.ui.label(CurrentTaskText.summary(ctx)).split("\n")
	assert_eq(lines.size(), 5, "种类、宝物、母港王宫、线索港、线索水手：%s" % [lines])
	assert_eq(lines[0], "当前委托：秘宝搜索")
	var treasure: int = TaskNativeFlow.original(ctx, "item", 92)
	assert_eq(lines[1], "要找的秘宝：%s" % main.ui.label(TaskUi.item(ctx, treasure)))
	assert_eq(lines[3], "线索：去%s的商会打听" % main.ui.label(TaskUi.port(ctx, port)))
	for line: String in lines:
		assert_false(line.contains("ui:"), "没有漏键：%s" % line)
	_clear()


func test_card_content_for_accept_and_paid_completion_only() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var label: Callable = main.ui.label
	_clear()
	_bank().write("v17", 0)
	_bank().write("v24", _stamp() + 20)
	_phase(3)
	var lisbon: int = ctx.data.id_of(&"original:port:0")
	var accepted: Dictionary = CommissionCardPainter.content(
		ctx, label, true, {"task": 3, "port": lisbon}
	)
	var eyebrow: String = accepted["eyebrow"]
	var kind: String = accepted["kind"]
	var seal: String = accepted["seal"]
	var crest: String = accepted["crest"]
	assert_eq(eyebrow, "接下委托")
	assert_eq(kind, main.ui.label(TextRef.ui("story.task_offer", [3])))
	assert_eq(seal, "commission.seal.m03")
	assert_eq(crest, "commission.crest.guild")
	var rows: Array = accepted["rows"]
	assert_eq(rows.size(), 2, "送信没有目标行：目的港、期限")
	var head: String = rows[0][0]
	var days_text: String = rows[1][1]
	assert_eq(head, "目的港：")
	assert_eq(days_text, main.ui.label(TextRef.ui("task.value.days", [20])))
	var port_name: String = main.ui.label(TaskUi.port(ctx, lisbon))
	var client: String = accepted["client"]
	assert_true(client.contains(port_name), "委托方写接委托港商会")
	var snapshot: Dictionary = TaskRules.current(ctx.state)
	_clear()
	var refused: Dictionary = {"task": 3, "port": lisbon, "snapshot": snapshot, "reward": 0}
	assert_eq(CommissionCardPainter.content(ctx, label, false, refused), {}, "拒绝、放弃没有报酬不出卡")
	var paid: Dictionary = refused.duplicate()
	paid["reward"] = 12500
	var done: Dictionary = CommissionCardPainter.content(ctx, label, false, paid)
	var done_eyebrow: String = done["eyebrow"]
	assert_eq(done_eyebrow, "委托完成")
	var done_rows: Array = done["rows"]
	assert_eq(done_rows.size(), 1, "完成卡不写目的港、期限，只写报酬")
	var reward_text: String = done_rows[0][1]
	var reward_red: bool = done_rows[0][2]
	assert_eq(reward_text, main.ui.label(DisplayFormat.purse(12500)))
	assert_true(reward_red, "报酬行标红")


func test_card_queues_waits_for_dialog_and_dismisses() -> void:
	if not ready_to_walk():
		return
	var cards: NoticeCards = main.notice_cards
	cards.time_scale = 0.0
	var busy: Array[bool] = [true]
	var saved: Callable = cards.blocked
	cards.blocked = func() -> bool: return busy[0]
	var painter: CommissionCardPainter = CommissionCardPainter.new()
	cards.push({"accepted": true, "kind": "无画法", "rows": []})
	assert_eq(cards.pending(), 0, "没有画法的内容不入队")
	cards.push({"accepted": true, "kind": "甲", "rows": [], "painter": painter})
	cards.push({"accepted": false, "kind": "乙", "rows": [], "painter": painter})
	await get_tree().process_frame
	assert_true(cards.showing().is_empty(), "对话在场时先不出")
	busy[0] = false
	await get_tree().process_frame
	var shown: Array[Dictionary] = cards.showing()
	assert_eq(shown.map(func(c: Dictionary) -> String: return c["kind"]), ["乙", "甲"], "新卡在上")
	var first: Control = cards.slots[0].card
	var view: Rect2 = first.get_viewport().get_visible_rect()
	assert_true(view.encloses(first.get_global_rect()), "停在画面里")
	assert_gt(first.get_global_rect().position.x, view.size.x * 0.5, "在右侧")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	cards._card_input(click, cards.slots[0])
	await get_tree().process_frame
	var second: Array[Dictionary] = cards.showing()
	assert_eq(second.map(func(c: Dictionary) -> String: return c["kind"]), ["甲"], "点卡片收起那张")
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"app_cancel"
	cancel.pressed = true
	cards._unhandled_input(cancel)
	await get_tree().process_frame
	assert_true(cards.showing().is_empty(), "取消键收起")
	cards.blocked = saved
	cards.time_scale = 1.0


## RC-197（RCW-0153）：商品输送领奖时同时有名声卡和委托完成卡；菜单开着都先排队，收起后两张都出，
## 完成卡不被名声卡顶掉（完成卡不带合并键）。事件走主界面的真实入口 GameMain._event。
func test_completion_card_survives_fame_card_after_menus_close() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var cards: NoticeCards = main.notice_cards
	cards.time_scale = 0.0
	var busy: Array[bool] = [true]
	var saved: Callable = cards.blocked
	cards.blocked = func() -> bool: return busy[0]
	_clear()
	_phase(1)
	var snapshot: Dictionary = TaskRules.current(ctx.state)
	_clear()
	var port: int = ctx.data.id_of(&"original:port:0")
	ctx.events.emit(
		&"world.fame_changed", {"kind": &"trade", "delta": 200, "value": 1400, "source": "story"}
	)
	ctx.events.emit(
		&"story.task_completed", {"task": 1, "port": port, "snapshot": snapshot, "reward": 1000}
	)
	await get_tree().process_frame
	assert_true(cards.showing().is_empty(), "菜单开着时先不出")
	assert_eq(cards.pending(), 2, "名声卡和完成卡都在队里")
	busy[0] = false
	await get_tree().process_frame
	var eyebrows: Array = cards.showing().map(
		func(card: Dictionary) -> String: return str(card.get("eyebrow", ""))
	)
	assert_eq(cards.showing().size(), 2, "收起后两张都出")
	assert_true(eyebrows.has("委托完成"), "委托完成卡没有被名声卡顶掉")
	cards.dismiss()
	cards.dismiss()
	cards.blocked = saved
	cards.time_scale = 1.0


func test_information_menu_shows_current_task() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = -1
	_clear()
	_phase(2)
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"keyboard")
	var seen: Array[String] = []
	var picked: Array[bool] = [false]
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		if w.menu_id() == &"fleet.information" and not picked[0]:
			picked[0] = true
			return {"op": UiWalker.PICK, "value": InfoMenuFlow.CURRENT_TASK}
		return {"op": UiWalker.CANCEL}
	walker.on_wait = func(w: UiWalker) -> void:
		if main.text_box.active:
			seen.append(main.text_box._text.text)
		var card: ConfirmCardSpec = main.ui.confirm_card.spec()
		if main.ui.confirm_card.visible and card != null and card.notice and card.caption != null:
			seen.append(main.ui.label(card.caption))
		await w.tree.process_frame
	var task: Callable = func() -> void: await InfoMenuFlow.run(ctx)
	var ended: bool = await walker.run(task, policy)
	report(walker, &"keyboard", ended)
	var expected: String = main.ui.label(TextRef.ui("story.task_offer", [2]))
	var found: bool = seen.any(
		func(text: String) -> bool:
			return text.contains("【主线目标】") and text.contains("【当前委托】") and text.contains(expected)
	)
	assert_true(found, "情报里看到当前委托：%s" % [seen])
	_clear()


## 卡片在场时视口或界面倍率变了，按新倍率重取尺寸并重画（截图时接受卡按启动倍率画成小白纸的那次）。
func test_card_relayouts_when_scale_changes() -> void:
	if not ready_to_walk():
		return
	var cards: NoticeCards = main.notice_cards
	cards.time_scale = 0.0
	var saved: Callable = cards.blocked
	cards.blocked = func() -> bool: return false
	cards.push({"accepted": true, "kind": "甲", "rows": [], "painter": CommissionCardPainter.new()})
	await get_tree().process_frame
	var card: Control = cards.slots[0].card
	card.size = Vector2(10, 10)
	cards._placed_for = []
	cards._process(0.0)
	var expected: Vector2 = CommissionCardPainter.new().card_size(UiScale.factor / 1.5)
	assert_eq(card.size, expected, "按当前倍率重排")
	cards.dismiss()
	cards.blocked = saved
	cards.time_scale = 1.0


func test_return_summary_and_card_include_action_and_destination() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var bank: StoryVars = _bank()
	bank.write("v16", 4)
	bank.write("v17", 9)
	for mode: int in [1, 3, 4, 5, 7, 8, 12]:
		_phase(mode, 2)
		bank.write("v18", 1)
		bank.write("v19", 1)
		for flag: String in ["flag_0", "flag_1", "flag_2"]:
			bank.set_flag(flag, false)
		var verb: String = "领酬" if mode <= 5 else "复命"
		assert_false(main.ui.label(CurrentTaskText.summary(ctx)).contains(verb))
		bank.set_flag("flag_0" if mode == 1 else ("flag_2" if mode in [3, 12] else "flag_1"), true)
		bank.write("v18", 0)
		bank.write("v19", 0)
		var stop: Dictionary = TaskGoal.next_stop(ctx, TaskRules.current(ctx.state))
		var port: int = stop["port"]
		var name: String = main.ui.label(TaskUi.port(ctx, port))
		var summary: String = main.ui.label(CurrentTaskText.summary(ctx))
		assert_true(summary.contains(verb) and summary.contains(name), summary)
		var found: bool = false
		for row: Array in CurrentTaskText.card(ctx).commission_rows:
			var value: TextRef = row[1]
			found = found or main.ui.label(value).contains(verb)
		assert_true(found)


func test_late_letter_returns_to_origin_guild_for_half_pay() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	_phase(3)
	var bank: StoryVars = _bank()
	bank.write("v16", 4)
	bank.write("v17", 9)
	bank.write("v24", _stamp() - 1)
	bank.set_flag("flag_1", false)
	bank.set_flag("flag_2", true)
	var origin: int = TaskNativeFlow.original(ctx, "port", 4)
	var destination: int = TaskNativeFlow.original(ctx, "port", 9)
	var before: Dictionary = ctx.state.to_dict()
	assert_eq(
		TaskGoal.next_stop(ctx, TaskRules.current(ctx.state)),
		{"port": origin, "building": TaskGoal.GUILD}
	)
	var summary: String = main.ui.label(CurrentTaskText.summary(ctx))
	assert_string_contains(summary, "回%s商会领酬" % main.ui.label(TaskUi.port(ctx, origin)))
	assert_string_contains(summary, "已逾期")
	assert_false(summary.contains(main.ui.label(TaskUi.port(ctx, destination))))
	assert_eq(ctx.state.to_dict(), before, "半薪由商会结算，查看指引不提前发放")
