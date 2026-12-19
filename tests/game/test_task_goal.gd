# 验收：无（A2 城市对账②，主导 11-20 派，DEC-MODERNIZE：开局目标之后目标条接当前委托的下一站）
# 下一站读法照 docs/research/public-task-targets.md；当前港就是下一站才高亮设施；开局目标优先；只读。
extends UiWalkTest


func before_each() -> void:
	await super.before_each()
	# 共享数据可能尚未重打包，宽度测试使用本分支界面文案。
	if main != null:
		main.ui.text_service._load_directory("res://content/text/ui", true)
	OpeningGoal.goals = {}
	StoryGoal.goals = {}


func after_each() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	StoryGoal.goals = StoryGoal.GOALS
	await super.after_each()


func _phase(mode: int, section: int = 0) -> void:
	session.ctx.state.story.public_phase = (section << 8) | mode


func _bank() -> StoryVars:
	return StoryVars.new(session.ctx.state.story, "public")


func _port(original: int) -> int:
	return TaskNativeFlow.original(session.ctx, "port", original)


func _stop(mode: int, section: int = 0) -> Dictionary:
	_phase(mode, section)
	return TaskGoal.next_stop(session.ctx, TaskRules.current(session.ctx.state))


func test_next_stop_per_task_kind() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var before: Dictionary = state.to_dict()
	var bank: StoryVars = _bank()
	bank.write("v16", 4)
	bank.write("v17", 9)
	bank.write("v18", 12)
	bank.write("v19", 30)
	assert_eq(_stop(1), {"port": _port(4), "building": TaskGoal.MARKET}, "运货第 0 节去 v16 交易所装货")
	assert_eq(_stop(1, 1), {"port": _port(9), "building": TaskGoal.MARKET}, "运货第 1 节去 v17 交易所交货")
	assert_eq(_stop(2), {"port": _port(4), "building": TaskGoal.MARKET}, "采购在 v16 交易所")
	assert_eq(_stop(3), {"port": _port(9), "building": TaskGoal.GUILD}, "送信去 v17 商会")
	assert_eq(_stop(4), {}, "剿海盗还剩海盗：先出海，不给设施")
	bank.write("v19", 0)
	assert_eq(_stop(4), {"port": _port(4), "building": TaskGoal.GUILD}, "打完回 v16 商会报告")
	assert_eq(_stop(5), {"port": _port(13), "building": TaskGoal.BANK}, "讨债先去 13 号港银行接手")
	assert_eq(_stop(5, 1), {}, "欠债人在哪儿读不出")
	var home: int = state.player_fleet().home_port_id
	assert_eq(_stop(9), {"port": home, "building": TaskGoal.PALACE}, "王宫委托回母港王宫")
	bank.write("v18", 1)
	var capital: int = state.nations[1].capital_port_id
	assert_eq(_stop(7, 1), {"port": capital, "building": TaskGoal.PALACE}, "递信去 v18 国首都王宫")
	_phase(0)
	assert_null(TaskGoal.current(ctx), "没有委托不显示")
	for slot: int in [16, 17, 18, 19]:
		bank.write("v%d" % slot, 0)
	assert_eq(state.to_dict(), before, "只读")


func test_strip_text_and_targets_follow_current_port() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var bank: StoryVars = _bank()
	bank.write("v16", 4)
	bank.write("v17", 9)
	_phase(3)
	var text: TextRef = TaskGoal.strip_text(ctx)
	assert_eq(text.id, &"ui:goal.task.to")
	var place: TextRef = text.args[1]
	assert_eq(place.id, &"ui:goal.place.%d" % TaskGoal.GUILD)
	assert_true(TaskGoal.is_task(ctx))
	state.world.current_port_id = _port(4)
	assert_eq(TaskGoal.strip_targets(ctx), [] as Array[int], "不在下一站：不高亮")
	state.world.current_port_id = _port(9)
	assert_eq(TaskGoal.strip_targets(ctx), [TaskGoal.GUILD] as Array[int], "在下一站：高亮商会")
	bank.write("v19", 3)
	_phase(4)
	assert_eq(TaskGoal.strip_text(ctx).id, &"ui:goal.task", "没有下一站只写种类")
	assert_eq(TaskGoal.strip_targets(ctx), [] as Array[int])
	_phase(0)
	for slot: int in [16, 17, 19]:
		bank.write("v%d" % slot, 0)


func test_story_goal_takes_first_line_and_task_moves_to_second() -> void:
	# RC-399（RCW-0229 那一段）：审判会后身上还有王宫委托，目标条第一行写剧情、第二行写委托，港图高亮剧情的设施。
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var phase: String = OpeningGoal.phase_text(state.story.personal_phase)
	StoryGoal.goals = {
		state.player.hero_id:
		[
			{"phase": phase, "text": "joao.father", "to": [7], "to_port": StoryGoal.ANY_PORT},
		]
	}
	_phase(9)
	assert_eq(TaskGoal.strip_text(ctx).id, &"ui:goal.story.joao.father", "第一行是剧情下一站")
	assert_eq(TaskGoal.strip_second(ctx).id, &"ui:goal.task.to", "委托挪到第二行")
	assert_false(TaskGoal.is_task(ctx), "第一行不是委托，照常带“目标：”")
	assert_eq(TaskGoal.strip_targets(ctx), [7] as Array[int], "港图高亮剧情的府邸，不是委托的王宫")
	StoryGoal.goals = {state.player.hero_id: [{"phase": phase, "text": "sail"}]}
	assert_eq(TaskGoal.strip_targets(ctx), TaskGoal.targets(ctx), "剧情这一步不认设施时退回委托的下一站")
	_phase(0)
	assert_eq(TaskGoal.strip_text(ctx).id, &"ui:goal.story.sail", "没有委托只写剧情")
	assert_null(TaskGoal.strip_second(ctx), "没有委托就没有第二行")
	StoryGoal.goals = {}
	assert_null(TaskGoal.strip_second(ctx), "没有剧情下一站也没有第二行")


## RC-399 B（用户 11-26）：剧情行收起时回落成没有剧情行的样子；目标键带参数，开局目标在时为空。
func test_collapsed_story_falls_back_to_task() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var phase: String = OpeningGoal.phase_text(state.story.personal_phase)
	StoryGoal.goals = {state.player.hero_id: [{"phase": phase, "text": "joao.sail5", "args": [5]}]}
	_phase(9)
	assert_eq(TaskGoal.story_key(ctx), "ui:goal.story.joao.sail5[5]", "目标键是文案键加参数")
	assert_eq(TaskGoal.strip_text(ctx, false).id, &"ui:goal.task.to", "收起后第一行写委托")
	assert_null(TaskGoal.strip_second(ctx, false), "收起后没有第二行")
	assert_true(TaskGoal.is_task(ctx, false), "收起后按委托点开“当前委托”")
	_phase(0)
	assert_null(TaskGoal.strip_text(ctx, false), "没有委托时整条隐藏")
	OpeningGoal.goals = {state.player.hero_id: [{"phase": phase, "text": "test.first"}]}
	assert_eq(TaskGoal.story_key(ctx), "", "开局目标在显示时没有剧情键")
	OpeningGoal.goals = {}
	StoryGoal.goals = {}
	assert_eq(TaskGoal.story_key(ctx), "")


func test_opening_goal_comes_first() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var phase: String = OpeningGoal.phase_text(state.story.personal_phase)
	OpeningGoal.goals = {state.player.hero_id: [{"phase": phase, "text": "test.first", "to": [2]}]}
	_phase(9)
	assert_eq(TaskGoal.strip_text(ctx).id, &"ui:goal.test.first", "开局目标还在时先写开局")
	assert_false(TaskGoal.is_task(ctx))
	assert_eq(TaskGoal.strip_targets(ctx), OpeningGoal.targets(state))
	OpeningGoal.goals = {}
	assert_eq(TaskGoal.strip_text(ctx).id, &"ui:goal.task.to", "开局收起后接委托")
	_phase(0)


func test_hud_hint_and_side_entry_for_task() -> void:
	if not ready_to_walk():
		return
	var hud: GameHud = main.presentation.hud
	var label: Callable = func(ref: TextRef) -> String: return String(ref.id)
	hud.set_goal(label, TextRef.ui("goal.task", [TextRef.ui("task.kind.9")]), false, true)
	assert_true(hud.goal_task, "写的是委托")
	assert_eq(hud.goal_strip.more.text, "ui:goal.task_hint")
	assert_false(hud.goal_strip.tag.visible, "委托一路不写“目标：”（主导 11-20：两个冒号别扭）")
	hud.set_goal(label, TextRef.ui("goal.sail"), false)
	assert_false(hud.goal_task, "开局目标照旧点开主角介绍")
	assert_true(hud.goal_strip.tag.visible, "开局目标照旧写“目标：”")
	assert_true(TravelInput.SIDEBAR.has(&"current_task"))
	assert_eq(TravelInput.SIDEBAR.find(&"current_task"), 7, "侧栏第 7 项")
	assert_eq(CityWalkFlow.SIDE_MENU_COUNT, TravelInput.SIDEBAR.size())


## RC-399：剧情下一站在上、委托在下时，目标条两行（羊皮纸换双行切图）；没有委托时收回单行。
func test_hud_second_line_for_task_under_story() -> void:
	if not ready_to_walk():
		return
	var hud: GameHud = main.presentation.hud
	var strip: GoalStrip = hud.goal_strip
	var label: Callable = func(ref: TextRef) -> String: return String(ref.id)
	var task: TextRef = TextRef.ui("goal.task", [TextRef.ui("task.kind.9")])
	hud.set_goal(label, TextRef.ui("goal.story.joao.father"), true, false, task)
	assert_true(strip.sub.visible, "第二行显示")
	assert_eq(strip.sub.text, "ui:goal.task", "第二行写委托")
	assert_eq(strip.text.text, "ui:goal.story.joao.father", "第一行写剧情")
	assert_true(strip.tag.visible, "第一行是剧情，照常写“目标：”")
	assert_false(strip.old.visible, "两行时不叠第三行旧目标")
	hud.set_goal(label, TextRef.ui("goal.story.joao.trial"), true, false, null)
	hud.set_goal(label, TextRef.ui("goal.story.joao.father"), true, false, null)
	assert_true(strip.old.visible or not strip.paper(), "单行时目标更新照旧留划线旧目标")
	hud.set_goal(label, TextRef.ui("goal.story.joao.father"), true, false, task)
	assert_false(strip.old.visible, "划线还没淡完就加第二行：旧目标立刻收起，不成三行")
	var k: float = 720.0 / 1080.0
	strip.fit(Vector2.ZERO, k)
	if strip.paper():
		assert_almost_eq(strip.size.y, GoalStrip.PAPER_DOUBLE * k, 0.5, "双行高")
	hud.set_goal(label, TextRef.ui("goal.story.sail"), false, false, null)
	assert_false(strip.sub.visible, "没有委托收回单行")
	hud.set_goal(label, null)


## RC-399：六位主角最长的剧情下一站（带“目标：”）在 1280 档单行放得下。
func test_longest_story_line_fits_at_1280() -> void:
	if not ready_to_walk():
		return
	var ui: GameUi = main.ui
	var strip: GoalStrip = main.presentation.hud.goal_strip
	var k: float = 720.0 / 1080.0
	var size: int = (
		TextFit.font_size(GoalStrip.PAPER_SIZE, k)
		if strip.paper()
		else ceili(UiSkinHd.MENU_SIZE * 1.5 * k)
	)
	var font: Font = strip.text.get_theme_font(&"font")
	var longest: String = ""
	var widest: float = 0.0
	var lines: Array[String] = [
		ui.label(TextRef.ui("goal.story.fame_chart", [40000])),
		ui.label(TextRef.ui("goal.story.fame", [40000]))
	]
	for id: int in StoryGoal.GOALS:
		for entry: Dictionary in StoryGoal.GOALS[id]:
			lines.append(ui.label(TextRef.ui("goal.story.%s" % entry["text"], _args(entry))))
	for line: String in lines:
		var width: float = font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if width > widest:
			widest = width
			longest = line
	strip.set_goal(ui.label(TextRef.ui("goal.caption")), longest)
	strip.fit(Vector2.ZERO, k)
	gut.p("最长一行：%s（%.0f 像素）" % [longest, widest])
	assert_true(strip.text.custom_minimum_size.x >= ceilf(widest), "1280 档放得下：%s" % longest)
	strip.set_goal("", "")


## 主导 11-20：离港（海上 current_port_id < 0）后高亮不残留。
func test_no_highlight_after_leaving_port() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var bank: StoryVars = _bank()
	bank.write("v17", 9)
	_phase(3)
	state.world.current_port_id = _port(9)
	assert_eq(TaskGoal.strip_targets(ctx), [TaskGoal.GUILD] as Array[int])
	state.world.current_port_id = -1
	assert_eq(TaskGoal.strip_targets(ctx), [] as Array[int], "海上不高亮")
	_phase(0)
	bank.write("v17", 0)


## 主导 11-20：最长的“委托·种类：去某港某设施”在 1280 档（k = 2/3）单行放得下，不截断。
func test_longest_task_line_fits_at_1280() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var ui: GameUi = main.ui
	var strip: GoalStrip = main.presentation.hud.goal_strip
	var k: float = 720.0 / 1080.0
	var size: int = (
		TextFit.font_size(GoalStrip.PAPER_SIZE, k)
		if strip.paper()
		else ceili(UiSkinHd.MENU_SIZE * 1.5 * k)
	)
	var font: Font = strip.text.get_theme_font(&"font")
	var palaces: Array[int] = []
	for nation: NationState in state.nations:
		palaces.append(nation.capital_port_id)
	for hero: int in OpeningGoal.HOME_PORTS:
		palaces.append(_port(OpeningGoal.HOME_PORTS[hero]))
	var longest: String = ""
	var widest: float = 0.0
	for mode: int in range(1, 13):
		var kind: TextRef = CurrentTaskText.kind(mode)
		var lines: Array[String] = [ui.label(TextRef.ui("goal.task", [kind]))]
		var building: int = [0, 0, 0, 6, 6, 8, 5, 5, 5, 5, 5, 5, 5][mode]
		var ports: Array[int] = []
		if building == TaskGoal.BANK:
			ports.append(_port(TaskGoal.DEBT_PORT))
		elif building == TaskGoal.PALACE:
			ports = palaces
		else:
			for port: PortLocation in state.port_locations:
				ports.append(port.id)
		for port: int in ports:
			var place: TextRef = TextRef.ui("goal.place.%d" % building, [TaskUi.port(ctx, port)])
			lines.append(ui.label(TextRef.ui("goal.task.to", [kind, place])))
			if mode in [1, 3, 4, 5, 7, 8, 12]:
				var back: TextRef = TextRef.ui(
					"goal.reward" if mode <= 5 else "goal.report", [place]
				)
				lines.append(ui.label(TextRef.ui("goal.task.back", [kind, back])))
		for line: String in lines:
			var width: float = font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			if width > widest:
				widest = width
				longest = line
	strip.set_goal(ui.label(TextRef.ui("goal.caption")), longest)
	strip.fit(Vector2.ZERO, k)
	gut.p("最长一行：%s（%.0f 像素）" % [longest, widest])
	assert_true(strip.text.custom_minimum_size.x >= ceilf(widest), "1280 档放得下：%s" % longest)


## 主导 11-20：“当前委托”改出只读羊皮纸委托卡；商会委托不写委托方，王宫委托写母港王宫。
func test_current_task_card() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	_phase(0)
	assert_null(CurrentTaskText.card(ctx), "没有委托不出卡")
	var bank: StoryVars = _bank()
	bank.write("v17", 1)
	_phase(3)
	var card: ConfirmCardSpec = CurrentTaskText.card(ctx)
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_COMMISSION)
	assert_true(card.notice, "只读，只有一个键")
	assert_eq(card.commission_mode, 3)
	assert_false(card.commission_rows.is_empty(), "带目的港等行")
	assert_null(card.commission_client, "商会委托不知道哪港接的，不写委托方")
	_phase(9)
	assert_not_null(CurrentTaskText.card(ctx).commission_client, "王宫委托写母港王宫")
	_phase(0)
	bank.write("v17", 0)


func _args(entry: Dictionary) -> Array:
	var args: Array = []
	if entry.has("name_port"):
		# RC-428：港名取参数；按改名后较长的“阿克苏姆”量宽度。
		args.append(TextRef.ui("name.value", ["阿克苏姆"]))
	if entry.get("text") in ["otto.seville_pub", "otto.seville_harbor"]:
		args.append(1)
	var extra: Array = entry.get("args", [])
	args.append_array(extra)
	return args


func test_return_targets_change_together() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var bank: StoryVars = _bank()
	bank.write("v16", 4)
	bank.write("v17", 9)
	var home: int = ctx.state.player_fleet().home_port_id
	for mode: int in [1, 3, 4, 5, 7, 8, 12]:
		bank.write("v18", 1)
		bank.write("v19", 1)
		for flag: String in ["flag_0", "flag_1", "flag_2"]:
			bank.set_flag(flag, false)
		var before: Dictionary = _stop(mode, 2)
		if mode in [4, 5, 12]:
			assert_eq(before, {})
		else:
			var outbound: int = before.get("port", -1)
			assert_eq(outbound, _port(9) if mode <= 3 else ctx.state.nations[1].capital_port_id)
		var building: int = {1: 0, 3: 6, 4: 6, 5: 8}.get(mode, 5)
		var port: int = home if mode > 5 else _port(13 if mode == 5 else 4)
		bank.set_flag("flag_0" if mode == 1 else ("flag_2" if mode == 12 else "flag_1"), true)
		bank.write("v19", 0)
		bank.write("v18", 0)
		ctx.state.world.current_port_id = port
		assert_eq(_stop(mode, 2), {"port": port, "building": building})
		assert_eq(TaskGoal.strip_text(ctx).id, &"ui:goal.task.back")
		assert_eq(TaskGoal.strip_targets(ctx), [building] as Array[int])
		assert_eq(TaskGoal.targets(ctx), [building] as Array[int])
		ctx.state.world.current_port_id = -1
		assert_true(TaskGoal.strip_targets(ctx).is_empty())


func test_royal_letter_section_one_uses_delivery_flag_only() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var home: int = ctx.state.player_fleet().home_port_id
	var bank: StoryVars = _bank()
	bank.write("v18", 1)
	bank.set_flag("flag_1", false)
	assert_eq(
		_stop(7, 1), {"port": ctx.state.nations[1].capital_port_id, "building": TaskGoal.PALACE}
	)
	bank.set_flag("flag_1", true)
	assert_eq(_stop(7, 1), {"port": home, "building": TaskGoal.PALACE})
	ctx.state.world.current_port_id = home
	assert_eq(TaskGoal.strip_targets(ctx), [TaskGoal.PALACE] as Array[int])
	var goal: TextRef = TaskGoal.current(ctx)
	assert_eq(goal.id, &"ui:goal.task.back")
	var action: TextRef = goal.args[1]
	assert_eq(action.id, &"ui:goal.report", "亲笔信送达后回王宫复命")
