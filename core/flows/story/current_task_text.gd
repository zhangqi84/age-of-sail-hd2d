# B1（11-02 审计，现代化改进，用户批准）：“当前委托”的文字，情报页与委托卡片共用。原版没有这个查看入口；
# 各项读法照 docs/research/public-task-targets.md 第 4 节（TaskRules.current），没有数据的行整行不写。只读，不取随机。
class_name CurrentTaskText
extends RefCounted

const GUILD_MODES: int = 5
const TREASURE_MODE: int = 11
const ENEMY_MODE: int = 12
## 原版国家号 0..5；7 表示没有敌国。
const NATION_COUNT: int = 6
## 卡片（甲 羊皮纸委托书，用户 2026-11-03）最多三行内容。
const CARD_ROWS: int = 3
## 只在情报页写、卡片上不写的行头。
const PAGE_ONLY: Array[StringName] = [&"ui:task.label.clue_port", &"ui:task.label.clue_person"]
## 完成卡不写的行头：目的港和期限交差后已没有意义。
const ACCEPT_ONLY: Array[StringName] = [&"ui:task.label.port", &"ui:task.label.days"]


## 委托种类：商会五种用原版类别名，王宫七种用现代名（秘宝搜索沿用 B1 的叫法）。
static func kind(mode: int) -> TextRef:
	if mode >= 1 and mode <= GUILD_MODES:
		return TextRef.ui("story.task_offer", [mode])
	if mode == TREASURE_MODE:
		return TextRef.ui("task.current.treasure_hunt")
	return TextRef.ui("task.kind.%d" % clampi(mode, 6, ENEMY_MODE))


## 情报“当前委托”整页：种类一行，下面逐行写目标、目的港、期限与线索。
static func summary(ctx: FlowContext, with_heading: bool = true) -> TextRef:
	var task: Dictionary = TaskRules.current(ctx.state)
	var mode: int = task["mode"]
	if mode == 0:
		return TextRef.ui("task.current.none")
	var text: TextRef = (
		TextRef.ui("task.current.kind", [kind(mode)]) if with_heading else kind(mode)
	)
	for row: Array in rows(ctx, task):
		var line: TextRef = TextRef.ui("task.current.row", [row[0], row[1]])
		text = TextRef.ui("task.current.join", [text, line])
	return text


## 情报“当前委托”整页的卡片版（A2 城市对账②，用户 11-03 纯文字通知改卡片）：与接委托时同一张羊皮纸
## 委托书，行同接受卡（目标、目的港、期限）。委托方只写王宫委托的母港王宫；商会委托不记接委托的港，不写。
## 没有委托时为 null（只出“没有委托”一句）。经典皮肤不认卡片，照旧出 summary 整页文字。
static func card(ctx: FlowContext) -> ConfirmCardSpec:
	var task: Dictionary = TaskRules.current(ctx.state)
	var mode: int = task["mode"]
	if mode == 0:
		return null
	var owner: TextRef = client(ctx, mode, -1) if mode > GUILD_MODES else null
	return ConfirmCardSpec.commission(mode, kind(mode), card_rows(ctx, task), owner)


## 内容行 [行头, 行值]（都是 TextRef），顺序：目标、目的港、期限、线索港、线索人物。
static func rows(ctx: FlowContext, task: Dictionary) -> Array[Array]:
	var result: Array[Array] = []
	var mode: int = task["mode"]
	var target: Array = _target(ctx, task)
	if not target.is_empty():
		result.append(target)
	var destination: TextRef = _destination(ctx, task)
	if destination != null:
		result.append(_row("port", destination))
	if task.has("days"):
		var days: int = task["days"]
		var left: TextRef = (
			TextRef.ui("task.value.days", [days]) if days >= 0 else TextRef.ui("task.value.overdue")
		)
		result.append(_row("days", left))
	if mode == TREASURE_MODE:
		if task.has("clue_port"):
			var clue_port: int = task["clue_port"]
			var clue: TextRef = TextRef.ui("task.value.clue_port", [_port(ctx, clue_port)])
			result.append(_row("clue_port", clue))
		if task.has("person"):
			var person: int = task["person"]
			result.append(_row("clue_person", _person(ctx, person)))
	return result


## 卡片内容行：接受卡为目标、目的港、期限；完成卡（reward ≥ 0）为目标、报酬，报酬为 0 不写。
static func card_rows(ctx: FlowContext, task: Dictionary, reward: int = -1) -> Array[Array]:
	var result: Array[Array] = []
	for row: Array in rows(ctx, task):
		var label: TextRef = row[0]
		if label.id in PAGE_ONLY or (reward >= 0 and label.id in ACCEPT_ONLY):
			continue
		result.append(row)
	if reward > 0:
		result.append(_row("reward", DisplayFormat.purse(reward)))
	return result.slice(0, CARD_ROWS)


## 委托方：商会委托写接委托港的商会，王宫委托写母港王宫。port 为港口 ID，没有时用母港。
static func client(ctx: FlowContext, mode: int, port: int) -> TextRef:
	var home: int = _home(ctx)
	if mode > GUILD_MODES:
		return TextRef.ui("task.value.palace", [TaskUi.port(ctx, home)])
	return TextRef.ui("task.value.guild", [TaskUi.port(ctx, port if port >= 0 else home)])


## 货物还没定时的说明；定了或不是货物委托返回空（public-task-targets.md 第 4 节第 4 条）。
## 运货、采购到交易所才写 v18、v19，献王到第 1 节接旨才写，此前的值是上一件委托的。
static func _goods_pending(ctx: FlowContext, task: Dictionary) -> TextRef:
	var mode: int = task["mode"]
	var section: int = task["section"]
	if mode == 1 and section == 0 and task.has("pickup"):
		var pickup: int = task["pickup"]
		return TextRef.ui("task.value.goods_load", [_port(ctx, pickup)])
	if mode == 2 and section == 0 and task.has("port"):
		var port: int = task["port"]
		return TextRef.ui("task.value.goods_order", [_port(ctx, port)])
	if mode == 6 and section < 2:
		return TextRef.ui("task.value.goods_grant", [TaskUi.port(ctx, _home(ctx))])
	return null


static func _target(ctx: FlowContext, task: Dictionary) -> Array:
	var mode: int = task["mode"]
	var pending: TextRef = _goods_pending(ctx, task)
	if pending != null:
		return _row("goods", pending)
	if task.has("goods"):
		var code: int = task["goods"]
		var quantity: int = task.get("quantity", 0)
		var goods: GoodsDef = ctx.data.goods(TaskNativeFlow.original(ctx, "goods", code))
		if goods != null:
			return _row("goods", TextRef.ui("task.value.goods", [goods.name, quantity]))
	if task.has("pirates"):
		var pirates: int = task["pirates"]
		return _row("target", TextRef.ui("task.value.pirates", [pirates]))
	if mode == GUILD_MODES and task.get("active", false) and task.has("person"):
		var debtor: int = task["person"]
		return _row("debtor", _person(ctx, debtor))
	if task.has("allies"):
		var allies: int = task["allies"]
		return _row("target", TextRef.ui("task.value.allies", [allies]))
	if task.has("points"):
		var points: int = task["points"]
		return _row("target", TextRef.ui("task.value.points", [points]))
	var treasure: int = task.get("treasure", 0)
	if mode == TREASURE_MODE and treasure > 0:
		return _row("treasure", TaskUi.item(ctx, TaskNativeFlow.original(ctx, "item", treasure)))
	var nation: int = task.get("nation", -1)
	if mode == ENEMY_MODE and nation >= 0 and nation < NATION_COUNT:
		var enemy: TextRef = TextRef.ui("task.value.enemy", [InvestigationText.nation(nation)])
		return _row("target", enemy)
	return []


static func _destination(ctx: FlowContext, task: Dictionary) -> TextRef:
	var stop: Dictionary = TaskGoal.next_stop(ctx, task)
	var back: TextRef = TaskGoal.return_place(ctx, task, stop)
	if back != null:
		return back
	if task["mode"] in [5, 12] and stop.is_empty():
		return null
	if task.has("port"):
		var port: int = task["port"]
		return _port(ctx, port)
	if task.get("home", false):
		var home: int = _home(ctx)
		return TextRef.ui("task.value.palace", [TaskUi.port(ctx, home)]) if home >= 0 else null
	var nation: int = task.get("nation", -1)
	var mode: int = task["mode"]
	if mode in [7, 8] and nation >= 0 and nation < mini(NATION_COUNT, ctx.state.nations.size()):
		var capital: int = ctx.state.nations[nation].capital_port_id
		var name: TextRef = InvestigationText.nation(nation)
		return TextRef.ui("task.value.capital", [name, TaskUi.port(ctx, capital)])
	return null


static func _home(ctx: FlowContext) -> int:
	var fleet: Fleet = ctx.state.player_fleet()
	return fleet.home_port_id if fleet != null else -1


static func _row(label: String, value: TextRef) -> Array:
	return [TextRef.ui("task.label." + label), value]


static func _port(ctx: FlowContext, original: int) -> TextRef:
	return TaskUi.port(ctx, TaskNativeFlow.original(ctx, "port", original))


static func _person(ctx: FlowContext, original: int) -> TextRef:
	return TaskUi.person(ctx, TaskNativeFlow.original(ctx, "person", original))
