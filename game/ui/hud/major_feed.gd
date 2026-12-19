# 甲级大事卡的取数（用户 2026-11-03 定稿；事件清单 docs/architecture/notice-events.md）。
# 把核心层事件拼成 MajorCardPainter 的卡片内容：授爵（任命状）、海战胜利（战报）、伙伴加入与俘获敌船（插画卡）。
# 海战一场按 combat.started → combat.ended 汇总（战前逃跑、投降不切海战，只有 ended）：掠夺、俘获、战斗名声先记下，胜利时出一张战报，
# 俘获敌船卡排在战报后面，不在战斗中途弹出。只读状态，不改状态、不取随机。
# 原版这些结果只在对话框里写一行，这里另出卡片，对话照旧（现代化改动）。
class_name MajorFeed
extends RefCounted

var _money: int = 0
var _items: Array[int] = []
var _captures: Array[int] = []
var _fame: Array[Dictionary] = []
var _in_battle: bool = false
var _story_depth: int = 0
var _story_ships: Array[int] = []
var _generation: int = 0


## 是否为真实会话切换事件（开新局、读档完成 app.loaded、退回标题）：用于同步清空剧情深度、暂存与排队旧卡。
static func resets_session(event: GameEvent) -> bool:
	if event == null:
		return false
	if event.type in [&"app.game_started", &"app.loaded"]:
		return true
	if event.type == &"app.phase_changed":
		var phase: Variant = event.data.get("phase", -1)
		if phase is int:
			var code: int = phase
			return code == GameFlow.Phase.TITLE
	return false


func reset_session() -> void:
	_reset()
	_story_depth = 0
	_story_ships.clear()
	_generation += 1


## 事件对应的卡片内容（可能多张，按弹出先后）；不出卡时为空。label 为 GameUi.label。
func contents(ctx: FlowContext, label: Callable, event: GameEvent) -> Array[Dictionary]:
	if resets_session(event):
		reset_session()
		return []
	var data: Dictionary = event.data
	var cards: Array[Dictionary] = []
	match event.type:
		&"story.event_started":
			_story_depth += 1
		&"story.event_finished":
			_story_depth = maxi(0, _story_depth - 1)
			if data.get("kind", FlowResult.Kind.OK) == FlowResult.Kind.LOAD_REQUESTED:
				_story_depth = 0
				_story_ships.clear()
			elif _story_depth == 0:
				for uid: int in _story_ships:
					cards.append(_story_ship(ctx, label, uid))
				_story_ships.clear()
		&"combat.started":
			_reset()
			_in_battle = true
		&"combat.loot":
			var money: int = data.get("money", 0)
			var item: int = data.get("item_id", -1)
			_money += maxi(0, money)
			if item >= 0:
				_items.append(item)
		&"world.fame_changed":
			var delta: int = data.get("delta", 0)
			if str(data.get("source", "")) == "combat" and delta != 0:
				_fame.append(data)
		&"fleet.ship_acquired":
			var uid: int = data.get("ship_uid", -1)
			var source: String = str(data.get("source", ""))
			if source == "capture":
				if _in_battle:
					_captures.append(uid)
				else:
					cards.append(_ship(ctx, label, uid))
			elif source == "story":
				# RC-212（RC26）：剧情领船（奥托“二百五”、若昂“海卢梅思二世”）也出得船大事卡，标题写“获得新船”。
				# RCW-0275：剧情脚本常在 activate_gift 后继续写入强化耐久与火炮，事件进行中先暂存 uid，
				# 等事件结束且弹出展示前再按实船数据刷新，避免卡片显示旧基础值（如巴克斯 80/0）。
				if _story_depth > 0:
					if uid >= 0 and not _story_ships.has(uid):
						_story_ships.append(uid)
				else:
					cards.append(_story_ship(ctx, label, uid))
		&"combat.ended":
			if str(data.get("outcome", "")) == "victory":
				# 战前就结束（对方认输等，没切进海战、没有 combat.started）时，没有可列的行不出空战报。
				var report: Dictionary = _report(ctx, label, data)
				var rows: Array = report.get("rows", [])
				if _in_battle or not rows.is_empty():
					cards.append(report)
			for uid: int in _captures:
				cards.append(_ship(ctx, label, uid))
			_reset()
		&"fame.rank_changed":
			var old: int = data.get("old", 0)
			var rank: int = data.get("new", 0)
			if rank > old:
				cards.append(_decree(ctx, label, old, rank))
		&"fleet.person_joined":
			var person_id: int = data.get("id", -1)
			cards.append(_person(ctx, label, person_id))
	return cards.filter(func(card: Dictionary) -> bool: return not card.is_empty())


func _reset() -> void:
	_money = 0
	_items.clear()
	_captures.clear()
	_fame.clear()
	_in_battle = false


## 任命状：颁授者 · 兹任命 · 主角名 · 为王国新爵位 · 空行 · 爵位：旧 → 新 · 日期。
func _decree(ctx: FlowContext, label: Callable, old: int, rank: int) -> Dictionary:
	var hero_id: int = ctx.state.player.hero_id
	var hero: Person = ctx.state.person(hero_id)
	if hero == null:
		return {}
	var title: String = _s(label, TextRef.ui("notice.major.decree.title"))
	var lines: Array = []
	var nation: int = NationDomain.hero_nation(ctx.state)
	if nation >= 0 and nation < CombatText.NATION_OFFSETS.size():
		var country: TextRef = InvestigationText.nation(nation)
		lines.append(
			["issuer", [[_s(label, TextRef.ui("notice.major.decree.issuer", [country])), false]]]
		)
	lines.append(["verb", [[_s(label, TextRef.ui("notice.major.decree.verb")), false]]])
	lines.append(["name", [[_s(label, InformationText.person_name(hero)), false]]])
	var new_rank: String = _s(label, InformationText.rank_name(ctx.data, hero_id, rank))
	var old_ref: TextRef = InformationText.rank_name(ctx.data, hero_id, old)
	if old == 0:
		old_ref = TextRef.ui("notice.major.decree.commoner")
	var old_rank: String = _s(label, old_ref)
	lines.append(
		["rank", [[_s(label, TextRef.ui("notice.major.decree.as")), false], [new_rank, true]]]
	)
	lines.append(["gap", []])
	var change: String = _s(label, TextRef.ui("notice.major.decree.change"))
	lines.append(["detail", [[change + old_rank + " → ", false], [new_rank, true]]])
	var date: GameDate = GameDate.for_display(ctx.state.calendar)
	var day: String = _s(label, TextRef.ui("save.date", [date.year, date.month, date.day]))
	lines.append(["date", [[day, false]]])
	return {
		"kind": "decree",
		"headline": _s(label, TextRef.ui("notice.major.headline.decree")),
		"title": title,
		"lines": lines,
	}


## 战报：击沉、俘获、战利品、名声；没有的项不写。
func _report(ctx: FlowContext, label: Callable, data: Dictionary) -> Dictionary:
	var rows: Array = []
	var unit: String = _s(label, TextRef.ui("notice.major.report.ships"))
	var sunk: int = data.get("sunk", 0)
	if sunk > 0:
		var head: String = _s(label, TextRef.ui("notice.major.report.enemy"))
		rows.append(
			[
				_s(label, TextRef.ui("notice.major.report.sunk")),
				[[head + " ", false], [str(sunk), true], [" " + unit, false]]
			]
		)
	var counted: int = data.get("captured", 0)
	var captured: int = maxi(counted, _captures.size())
	if captured > 0:
		var value: Array = [[str(captured), true], [" " + unit, false]]
		var names: Array[String] = []
		for uid: int in _captures:
			var ship: Ship = ctx.state.ship(uid)
			if ship != null:
				names.append(_text(label, InformationText.ship_name(ship)))
		if not names.is_empty():
			var comma: String = _s(label, TextRef.ui("notice.list_sep"))
			value.append(
				[_s(label, TextRef.ui("notice.major.report.names", [comma.join(names)])), false]
			)
		rows.append([_s(label, TextRef.ui("notice.major.report.captured")), value])
	var loot: Array = _loot(ctx, label)
	if not loot.is_empty():
		rows.append([_s(label, TextRef.ui("notice.major.report.loot")), loot])
	var fame: Array = []
	for change: Dictionary in _fame:
		var kind: StringName = StringName(str(change.get("kind", "")))
		if not NoticeFeed.FAME_LABELS.has(kind):
			continue
		var offset: int = NoticeFeed.FAME_LABELS[kind]
		var head: String = _s(label, TextRef.ui("notice.fame.kind", [InformationText.menu(offset)]))
		var delta: int = change.get("delta", 0)
		var sign: String = "+" if delta > 0 else "-"
		if not fame.is_empty():
			fame.append([_s(label, TextRef.ui("notice.list_sep")), false])
		fame.append([head + " ", false])
		fame.append([sign + DisplayFormat.money(absi(delta)), true])
	if not fame.is_empty():
		rows.append([_s(label, TextRef.ui("notice.major.report.fame")), fame])
	return {
		"kind": "report",
		"headline": _s(label, TextRef.ui("notice.major.headline.victory")),
		"title": _s(label, TextRef.ui("notice.major.report.title")),
		"rows": rows,
	}


func _loot(ctx: FlowContext, label: Callable) -> Array:
	var value: Array = []
	if _money > 0:
		value.append([_s(label, DisplayFormat.purse(_money)), true])
	var comma: String = _s(label, TextRef.ui("notice.list_sep"))
	for item: int in _items.slice(0, NoticeFeed.MAX_ITEMS):
		var name: String = _s(label, TaskUi.item(ctx, item))
		value.append([(comma if not value.is_empty() else "") + name, false])
	if _items.size() > NoticeFeed.MAX_ITEMS:
		value.append([_s(label, TextRef.ui("notice.loot_more", [_items.size()])), false])
	return value


## 伙伴加入：半身像、名字、“航海 N · 战斗 N · 剑术 N”、“已加入舰队”。
func _person(ctx: FlowContext, label: Callable, person_id: int) -> Dictionary:
	var person: Person = ctx.state.person(person_id)
	if person == null:
		return {}
	var portrait: StringName = PortraitIds.person(person, PortraitIds.nation(person, Callable()))
	var stats: Array = []
	var pairs: Array = [
		["notice.major.person.navigation", person.nav_level],
		["notice.major.person.battle", person.battle_level],
		["notice.major.person.sword", person.swordplay],
	]
	for pair: Array in pairs:
		_stat(stats, label, pair)
	var joined: Array = [[_s(label, TextRef.ui("notice.major.person.joined")), false]]
	return {
		"kind": "frame",
		"headline": _s(label, TextRef.ui("notice.major.headline.joined")),
		"picture": String(portrait) + ":bust" if portrait != &"" else "",
		"bust": true,
		"name": _s(label, InformationText.person_name(person)),
		"lines": [stats, joined],
	}


## 剧情得船卡弹出前按当前实船刷新数值（RCW-0275：跨会话作废丢弃；防止跨事件链式改船后展示旧快照，
## 若船已无编队描述则保留原卡不覆写为 0/0）。
func refresh(ctx: FlowContext, label: Callable, card: Dictionary) -> Dictionary:
	if card.has("_refresh_gen"):
		var gen: Variant = card.get("_refresh_gen")
		if not (gen is int):
			return {}
		var card_gen: int = gen
		if card_gen != _generation:
			return {}
	if ctx == null or not card.has("_refresh_ship_uid"):
		return card
	var uid: int = card.get("_refresh_ship_uid", -1)
	var ship: Ship = ctx.state.ship(uid)
	if ship == null or ShipRules.descriptor(ctx.state, uid) == null:
		return card
	var headline: String = str(card.get("_refresh_headline", "notice.major.headline.acquired"))
	var updated: Dictionary = _ship(ctx, label, uid, headline)
	if updated.is_empty():
		return card
	updated["_refresh_ship_uid"] = uid
	updated["_refresh_headline"] = headline
	updated["_refresh_gen"] = _generation
	return updated


func _story_ship(ctx: FlowContext, label: Callable, uid: int) -> Dictionary:
	var headline: String = "notice.major.headline.acquired"
	var card: Dictionary = _ship(ctx, label, uid, headline)
	if not card.is_empty():
		card["_refresh_ship_uid"] = uid
		card["_refresh_headline"] = headline
		card["_refresh_gen"] = _generation
	return card


## 俘获敌船：船图、船名、“耐久 N · 水手上限 N · 火炮 N”、“已编入舰队（第 N 艘）”。
func _ship(
	ctx: FlowContext, label: Callable, uid: int, headline: String = "notice.major.headline.captured"
) -> Dictionary:
	var ship: Ship = ctx.state.ship(uid)
	if ship == null:
		return {}
	var desc: FleetShip = ShipRules.descriptor(ctx.state, uid)
	var stats: Array = []
	var pairs: Array = [
		["notice.major.ship.durability", desc.max_durability if desc != null else 0],
		["notice.major.ship.crew", ship.crew_capacity],
		["notice.major.ship.cannons", desc.cannons if desc != null else 0],
	]
	for pair: Array in pairs:
		_stat(stats, label, pair)
	var lines: Array = [stats]
	var order: int = InformationText.fleet_order(ctx.state, uid)
	if order > 0:
		(
			lines
			. append(
				[
					[_s(label, TextRef.ui("notice.major.ship.joined")) + " ", false],
					[str(order), true],
					[" " + _s(label, TextRef.ui("notice.major.ship.joined_tail")), false],
				]
			)
		)
	var key: StringName = ctx.data.key_of(&"ship_types", ship.type_id)
	return {
		"kind": "frame",
		"headline": _s(label, TextRef.ui(headline)),
		"picture": String(key) + ":card" if key != &"" else "",
		# 竖版船卡（3:4，美术待出，用户 11-03 定）：有就优先用，没有退回横版加模糊底。
		"picture_tall": String(key) + ":card_v" if key != &"" else "",
		"bust": false,
		"name": _text(label, InformationText.ship_name(ship)),
		"lines": lines,
	}


## 追加“名称 N”一项，项间用“ · ”隔开；数字朱红。
func _stat(segments: Array, label: Callable, pair: Array) -> void:
	var key: String = pair[0]
	var value: int = pair[1]
	var head: String = ("  ·  " if not segments.is_empty() else "") + _s(label, TextRef.ui(key))
	segments.append([head + " ", false])
	segments.append([str(value), true])


## 船名可能是玩家起的名字（String）或原版文字（TextRef）。
static func _text(label: Callable, text: Variant) -> String:
	if text is TextRef:
		var shown: String = label.call(text)
		return shown
	return str(text)


static func _s(label: Callable, ref: TextRef) -> String:
	var text: String = label.call(ref)
	return text
