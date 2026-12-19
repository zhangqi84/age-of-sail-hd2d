# #157/#158：中文MAIN1C84F任务族；证据与国籍边界见M5-B复核。
class_name EndingFlow
extends RefCounted

const SAVE_MESSAGE: StringName = &"dos-zh:MESSAGE.DAT:byte:000054BB"
const TERMINAL_MESSAGES: Dictionary = {
	0x10: &"dos-zh:MESSAGE.DAT:byte:000070BF",
	0x18: &"dos-zh:MESSAGE.DAT:byte:00007001",
	0x19: &"dos-zh:MESSAGE.DAT:byte:00007060",
	0x1a: &"dos-zh:MESSAGE.DAT:byte:00006FAE"
}
## A4 结-13：主线、爵位到顶结局前存过档时，回标题出的短讯。
const TITLE_NOTICE: String = "title.notice.ending_save"
# END0483..04F5的兼容校验键只绑定这六组；不是图号/人物身份映射。
const DUKE_NATIONALITIES: Dictionary = {0: 0, 1: 1, 2: 3, 3: 5, 4: 4, 5: 2}
# 175D君主头像只有六国（图号6..11）。
const DUKE_MONARCHS: int = 6
## END.EXE 的两首曲子按 MAIN 请求号表示（E870：请求 1 → D2 第 18 行，请求 2 → 第 21 行）。
const ENDING_DIALOGUE_MUSIC: int = 1
const ENDING_CLOSING_MUSIC: int = 2
## END 文件 E96：退出前淡出计数 78h。
const ENDING_FADE_OUT: int = 0x78
## A4：结局键（记“这台机器看过哪个结局”、跳过确认据此给“跳过全部”）。主线为 main_<终止参数>。
const KEY_MAIN: String = "main_%d"
const KEY_ENNOBLED: String = "ennobled"
const KEY_RETIRED: String = "retired"


static func run(session: GameSession, trigger: FlowResult) -> FlowResult:
	var ctx: FlowContext = session.ctx
	# 中文1C84F/1C85E：结束存档与结局入口清除持续效果音。
	AudioCues.sfx_clear(ctx)
	var owner: GameState = ctx.state
	var param: int = trigger.value
	var catalog: Dictionary = ctx.data.ending_sequences()
	var routes: Dictionary = catalog.get("routes", {})
	# 主线路线键以主角ID索引，与终止参数同一数值空间；F4来源以data.reason区分，
	# 非F4先查终止参数，内容包新增ID为16/24/25/26的人物不会被误判。
	var from_f4: bool = trigger.data.get("reason", "") == "ending"
	# C1：仅退休存档读回只重放生涯画面，不再显示1016或提供保存。
	var replay: bool = trigger.data.get("replay", false)
	if not from_f4 and TERMINAL_MESSAGES.has(param):
		ctx.events.emit(&"audio.music", {"track": 0x14})
		if param == 0x10:
			if not replay:
				var message: StringName = TERMINAL_MESSAGES[param]
				await ctx.ui.show_text(TextRef.of(message, terminal_arguments(owner, param)))
				if ctx.state != owner:
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
				# 用户决定6230592924：退休新增一次保存机会；1016仍先显示。退休存档不能继续，回标题不出短讯。
				await SaveEntryFlow.ending_save(session, 2, terminal_mark(param))
				if ctx.state != owner:
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			ctx.events.emit(&"app.ending_started", {"kind": &"career", "param": param})
			var lines: Array[Dictionary] = _career_lines(ctx, owner, param)
			var retired: Dictionary = _spec(owner, param, true, lines)
			retired["card"] = career_card(ctx, owner, param)
			var completed: bool = await _present(session, owner, retired)
			if session.ctx != ctx or ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			_seen(ctx, retired, completed)
			if not completed:
				return FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE)
		else:
			var message: StringName = TERMINAL_MESSAGES[param]
			await ctx.ui.show_text(TextRef.of(message, terminal_arguments(owner, param)))
			if ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if session.ending_presenter.is_valid():
				return await _defeat(session, trigger)
	elif routes.has(str(param)) or param == 0x0f:
		await ctx.ui.show_text(TextRef.of(SAVE_MESSAGE))
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		# CAF=82只失效原地图缓存；现代读档CityService.reset，不写GameState。
		owner.settings.enabled_option_1 = false
		if param != 0x0f:
			owner.settings.enabled_option_6 = false
		# 用户决定：主线与0F存档照原版，不写终局标记，读回按resume_point继续游戏。
		var saved: bool = await SaveEntryFlow.ending_save(session, 3 if param == 0x0f else 2)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		# A4 结-13（用户 11-14 定）：结局前存过档，回标题时出短讯告诉玩家这个档能读回继续。
		session.title_notice = TextRef.ui(TITLE_NOTICE) if saved else null
		# 缺口 #9：原版 END.EXE 自带两首曲子（与 D2 第 18、21 行逐字节相同），不经 MAIN 选曲：
		# 主角对白段循环第 18 行（请求 1），淡出 14h 后换第 21 行（请求 2）放背景图与历史收尾，
		# 退出前淡出 78h。换曲点由演出层（或下面的文字视图）按 music_switch 发出。
		ctx.events.emit(&"audio.music", {"track": ENDING_DIALOGUE_MUSIC})
		var career: bool = param == 0x0f
		ctx.events.emit(
			&"app.ending_started",
			{"kind": &"career" if career else &"main", "hero": owner.player.hero_id, "param": param}
		)
		var lines: Array[Dictionary] = []
		var switch_at: int = -1
		var hero: Person = owner.person(owner.player.hero_id)
		if career:
			# 现代化改动（RC-200）：原END只对六个原籍组合调175D，改投他国的主角会跳过授爵五句；
			# 五句只用名和姓，按结局设计稿对任一主角都显示，君主头像按现属国（duke_nation）。
			if hero != null:
				var extra: Array = catalog.get("extra_175d", [])
				lines.append_array(_original_lines(extra, _names(hero)))
			switch_at = lines.size()
			lines.append_array(_career_lines(ctx, owner, param))
		else:
			var route: Array = routes[str(param)]
			lines.append_array(_original_lines(route, _names(hero)))
			var history: Array = catalog.get("history", [])
			switch_at = lines.size()
			lines.append_array(_original_lines(history))
		var spec: Dictionary = _spec(owner, param, career, lines)
		spec["music_switch"] = switch_at
		if career:
			spec["card"] = career_card(ctx, owner, param)
		var completed: bool = await _present(session, owner, spec)
		if session.ctx != ctx or ctx.state != owner:
			session.title_notice = null
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		_seen(ctx, spec, completed)
		ctx.events.emit(&"audio.stop", {"fade_count": ENDING_FADE_OUT})
		if not completed:
			return FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE)
	else:
		Diagnostics.warn(&"app.ending_unknown", {"value": param})
	# DEC-M5-PRODUCT：MAIN/END原进程结束在现代统一回标题；失败原已回开始。
	return FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE)


static func _defeat(session: GameSession, trigger: FlowResult) -> FlowResult:
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	var spec: Dictionary = _spec(owner, trigger.value, true, [])
	spec["kind"] = &"defeat"
	var card: Dictionary = career_card(ctx, owner, trigger.value)
	var date: GameDate = GameDate.from_calendar(owner.calendar)
	card["title"] = TextRef.ui("ending.defeat.title")
	card["date"] = TextRef.ui("ending.defeat.date", [date.year, date.month, date.day])
	var reason: StringName = trigger.data.get("defeat_reason", &"unknown")
	spec["defeat_reason"] = reason
	card["reason"] = TextRef.ui("ending.defeat." + String(reason))
	var latest: SaveSlotStatus = SaveEntryFlow.latest_loadable_status(session)
	if latest != null:
		card["load_slot"] = latest.slot
		card["summary"] = SaveEntryFlow.slot_label(
			session, latest.slot, [latest.info], latest.slot.trim_prefix("slot_").to_int()
		)
	spec["card"] = card
	ctx.events.emit(&"app.ending_started", {"kind": &"defeat", "param": trigger.value})
	var completed: bool = await _present(session, owner, spec)
	if session.ctx != ctx or ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if completed and latest != null and spec.get("action") == &"load_latest":
		var result: FlowResult = await SaveEntryFlow.load_slot_direct(session, latest.slot)
		if result.kind == FlowResult.Kind.LOAD_REQUESTED:
			return result
	return FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE)


## A4：结局键。主线按终止参数（内容包新增路线同样适用），0Fh 爵位到顶，10h 退休；失败结束返回空串。
static func ending_key(param: int, career: bool) -> String:
	if not career:
		return KEY_MAIN % param
	if param == 0x0f:
		return KEY_ENNOBLED
	if param == 0x10:
		return KEY_RETIRED
	return ""


## 演出放完（没有被读档打断、没有中途退出）才算看过；组合根收到事件后记进偏好。
static func _seen(ctx: FlowContext, spec: Dictionary, completed: bool) -> void:
	var key: String = spec.get("key", "")
	if completed and not key.is_empty():
		ctx.events.emit(&"app.ending_seen", {"key": key})


## 175D君主头像的国籍：现属国在六国内取现属国，否则退回原籍兼容键；-1表示未知。
static func duke_nation(hero: Person) -> int:
	if hero == null:
		return -1
	if hero.nation_id >= 0 and hero.nation_id < DUKE_MONARCHS:
		return hero.nation_id
	return DUKE_NATIONALITIES.get(hero.id, -1)


## C1：退休（终止参数10）存档的终局标记；读回时据此重放生涯画面后回标题。
## 主线与0F不写标记（用户决定，照原版可继续游戏）。
static func terminal_mark(param: int) -> Dictionary:
	return {"param": param, "source": "terminal"}


## C1：由终局存档标记重建结局触发结果；标记缺失或非退休参数返回null。
static func replay_trigger(mark: Dictionary) -> FlowResult:
	if mark.is_empty():
		return null
	var param: int = mark.get("param", -1)
	if param != 0x10:
		return null
	var result: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, param)
	result.data["replay"] = true
	return result


# #164/6230969507：固定core数据投影；image只保留未绑定字符串key。
static func _spec(
	owner: GameState, param: int, career: bool, lines: Array[Dictionary]
) -> Dictionary:
	return {
		"kind": &"career" if career else &"main",
		"param": param,
		"hero": owner.player.hero_id,
		"key": ending_key(param, career),
		"lines": lines
	}


static func _original_lines(rows: Array, args: Array = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in rows:
		var text_id: String = row["text_id"]
		var layout: String = row["layout"]
		result.append(
			{
				"text": TextRef.of(StringName(text_id), args),
				"layout": StringName(layout),
				"image": ""
			}
		)
	return result


static func _present(session: GameSession, owner: GameState, spec: Dictionary) -> bool:
	if session.ending_presenter.is_valid():
		var completed: bool = await session.ending_presenter.call(spec)
		if not completed and session.ctx != null and session.ctx.state == owner:
			Diagnostics.warn(&"ending.presentation_interrupted")
		return completed
	return await play_text(session.ctx, owner, spec)


## 无绑定/临时文字视图共用等待；不取业务随机、不修改状态。
static func play_text(ctx: FlowContext, owner: GameState, spec: Dictionary) -> bool:
	var lines: Array = spec["lines"]
	var switch_at: int = spec.get("music_switch", -1)
	for index: int in lines.size():
		if ctx.state != owner:
			return false
		if index == switch_at:
			ctx.events.emit(&"audio.music", {"track": ENDING_CLOSING_MUSIC})
		var line: Dictionary = lines[index]
		var text: TextRef = line["text"]
		ctx.events.emit(
			&"app.ending_line", {"index": index, "layout": line["layout"], "image": line["image"]}
		)
		if text.id == &"ui:ending.career.title":
			ctx.events.emit(
				&"app.ending_career", {"reason": "retired" if spec["param"] == 0x10 else "ennobled"}
			)
		if ctx.state != owner:
			return false
		await ctx.ui.show_text(text)
		if ctx.state != owner:
			return false
	return true


static func _names(hero: Person) -> Array:
	var first: Variant = InformationText.person_first(hero)
	var last: Variant = (
		hero.custom_last_name
		if not hero.custom_last_name.is_empty()
		else TextRef.of(StringName(hero.last_name_text_id))
	)
	return [first, last]


static func terminal_arguments(state: GameState, param: int) -> Array:
	var names: Array = _names(state.person(state.player.hero_id))
	var date: GameDate = GameDate.from_calendar(state.calendar)
	# MAIN1CA76..7A传年BYTE+1；原文自身含15前缀。退休在旧月日重置之前。
	var month: int = 12 if param == 0x10 else date.month
	var day: int = 31 if param == 0x10 else date.day
	return [state.calendar.year_offset + 1, month, day] + names + names


static func _career_lines(ctx: FlowContext, owner: GameState, param: int) -> Array[Dictionary]:
	var hero: Person = owner.person(owner.player.hero_id)
	var date: GameDate = GameDate.from_calendar(owner.calendar)
	var reason: String = "retired" if param == 0x10 else "ennobled"
	var month: int = 12 if param == 0x10 else date.month
	var day: int = 31 if param == 0x10 else date.day
	var texts: Array[TextRef] = [
		TextRef.ui("ending.career.title"),
		TextRef.ui(
			"ending.career." + reason, [InformationText.person_name(hero), date.year, month, day]
		)
	]
	texts.append_array(career_statistics(ctx, param))
	var result: Array[Dictionary] = []
	for text: TextRef in texts:
		result.append({"text": text, "layout": &"narration", "image": ""})
	return result


## 用户决定6230592924：现代只读统计；复用既有查询，不增加持久字段/业务随机。
static func career_statistics(ctx: FlowContext, _param: int) -> Array[TextRef]:
	var result: Array[TextRef] = [TextRef.ui("ending.stats.title")]
	var numbers: Dictionary = career_numbers(ctx)
	if numbers.has("name"):
		result.append(TextRef.ui("ending.stats.name", [numbers["name"]]))
		if numbers.has("rank"):
			var rank: Variant = numbers["rank"]
			result.append(TextRef.ui("ending.stats.rank", [rank]))
	if numbers.has("money"):
		for key: String in ["money", "deposit", "debt", "ships"]:
			result.append(TextRef.ui("ending.stats." + key, [_number(numbers, key)]))
	if numbers.has("discoveries"):
		result.append(TextRef.ui("ending.stats.discoveries", [_number(numbers, "discoveries")]))
	if numbers.has("months"):
		var months: int = _number(numbers, "months")
		result.append(
			TextRef.ui("ending.stats.duration", [IntOps.div_trunc(months, 12), months % 12])
		)
	return result


## A4 结-11（统计卡居中横卡）：主角、爵位、日期句与“项目—数值”两列，与 career_statistics 同一组数字。
## 返回 {hero, name, rank（TextRef 参数，可缺）, date（TextRef）, rows: [{key, label, value}]}；
## 金额三行按持有金钱拆成金块、金币（DisplayFormat.purse）。只读。
static func career_card(ctx: FlowContext, owner: GameState, param: int) -> Dictionary:
	var hero: Person = owner.person(owner.player.hero_id)
	var date: GameDate = GameDate.from_calendar(owner.calendar)
	var reason: String = "retired" if param == 0x10 else "ennobled"
	var month: int = 12 if param == 0x10 else date.month
	var day: int = 31 if param == 0x10 else date.day
	var numbers: Dictionary = career_numbers(ctx)
	var card: Dictionary = {
		"hero": owner.player.hero_id,
		"name": InformationText.person_name(hero) if hero != null else "",
		"date":
		TextRef.ui(
			"ending.career." + reason,
			[InformationText.person_name(hero) if hero != null else "", date.year, month, day]
		),
		"rows": [],
	}
	# 没有爵位时统计卡不写“没有”，头像下只留全名。
	if numbers.has("rank") and numbers.get("titled", true):
		card["rank"] = numbers["rank"]
	var rows: Array[Dictionary] = []
	if numbers.has("money"):
		for key: String in ["money", "deposit", "debt"]:
			rows.append(_row(key, DisplayFormat.purse(_number(numbers, key))))
	if numbers.has("discoveries"):
		rows.append(
			_row(
				"discoveries",
				TextRef.ui("ending.stats.value.discoveries", [_number(numbers, "discoveries")])
			)
		)
	if numbers.has("ships"):
		rows.append(
			_row("ships", TextRef.ui("ending.stats.value.ships", [_number(numbers, "ships")]))
		)
	if numbers.has("months"):
		var months: int = _number(numbers, "months")
		rows.append(
			_row(
				"duration",
				TextRef.ui(
					"ending.stats.value.duration", [IntOps.div_trunc(months, 12), months % 12]
				)
			)
		)
	card["rows"] = rows
	return card


static func _row(key: String, value: TextRef) -> Dictionary:
	return {"key": key, "label": TextRef.ui("ending.stats.label." + key), "value": value}


static func _number(numbers: Dictionary, key: String) -> int:
	var value: int = numbers[key]
	return value


## 统计用的数字：name（主角全名）、rank（爵位名参数）、money、deposit、debt、ships、discoveries、
## months（航海月数）。服务缺了的项不出现。
static func career_numbers(ctx: FlowContext) -> Dictionary:
	var result: Dictionary = {}
	var economy: EconomyService = ctx.services.economy
	if economy != null:
		var hero: Person = economy.hero()
		if hero != null:
			result["name"] = InformationText.person_name(hero)
			if ctx.services.fleet != null:
				var info: Dictionary = ctx.services.fleet.get_person_info(hero.id, true)
				var fields: Array = info.get("fields", [])
				for field: Dictionary in fields:
					if field.get("key") == &"rank":
						var rank: TextRef = field["value"]
						if not rank.args.is_empty():
							result["rank"] = rank.args[0]
							result["titled"] = field.get("titled", true)
		result["money"] = economy.get_money()
		var balance: int = BankRules.balance(
			ctx.state.player.bank_hundreds, ctx.state.player.bank_remainder
		)
		result["deposit"] = maxi(0, balance)
		result["debt"] = maxi(0, -balance)
		result["ships"] = economy.cargo_ships().size()
	if ctx.services.world is WorldService and ctx.data != null:
		var count: int = 0
		for definition: Dictionary in ctx.data.table(&"discoveries"):
			var identifier: int = definition["id"]
			var site: DiscoveryState = (ctx.services.world as WorldService).discovery(identifier)
			if site != null and site.discovered:
				count += 1
		result["discoveries"] = count
	if ctx.services.calendar != null and ctx.data != null:
		var initial: Dictionary = ctx.data.initial_state()
		var calendar_data: Dictionary = initial["calendar"]
		var start_calendar: Calendar = Calendar.from_dict(calendar_data)
		if start_calendar != null:
			var start: GameDate = GameDate.from_calendar(start_calendar)
			# C2：航海时长按实际日历；原1016消息的12/31参数只属terminal_arguments。
			var end: GameDate = ctx.services.calendar.get_date()
			var months: int = (end.year - start.year) * 12 + end.month - start.month
			if end.day < start.day:
				months -= 1
			result["months"] = maxi(0, months)
	return result
