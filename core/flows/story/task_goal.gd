# A2 城市对账②（主导 11-20 派，现代化改进 DEC-MODERNIZE）：开局目标之后，港内“目标”条接着写当前委托的下一站；
# RC-399（11-26）：有剧情下一站（StoryGoal）时剧情写第一行、委托挪到第二行。
# 只读：读 TaskRules.current 与舰队母港，不写状态、不取随机、不推进剧情。读法照 docs/research/public-task-targets.md，
# 与情报“当前委托”同源（CurrentTaskText）；下一站只取能从委托变量确定的那一处，确定不了时只写种类、不高亮设施。
class_name TaskGoal
extends RefCounted

## FacilityMenuFlow.BUILDINGS 下标：交易所、王宫、商会、银行。
const MARKET: int = 0
const PALACE: int = 5
const GUILD: int = 6
const BANK: int = 8
## 讨债接手的银行港（原版港号，TaskRules.DEBT_PORT）。
const DEBT_PORT: int = 13
const PIRATE_MODE: int = 4
const DEBT_MODE: int = 5


## 目标条第一行：开局目标优先（OpeningGoal），其次剧情下一站（StoryGoal，RC-399），都没有时写当前委托。
## with_story 为假时剧情下一站收起（RC-399 用户 11-26 定 B：只在目标变化时闪现），回落成没有剧情行的样子。
static func strip_text(ctx: FlowContext, with_story: bool = true) -> TextRef:
	if ctx == null:
		return null
	var opening: TextRef = OpeningGoal.current(ctx.state)
	if opening != null:
		return opening
	var story: TextRef = StoryGoal.current(ctx.state) if with_story else null
	return story if story != null else current(ctx)


## 目标条第二行：第一行是剧情下一站时，身上有委托就把委托写在第二行；其余情况没有第二行。
static func strip_second(ctx: FlowContext, with_story: bool = true) -> TextRef:
	if ctx == null or not with_story or OpeningGoal.current(ctx.state) != null:
		return null
	if StoryGoal.current(ctx.state) == null:
		return null
	return current(ctx)


## 此刻目标条剧情行的“目标键”（文案键加参数）；开局目标在显示或没有剧情下一站时为空。
## 用来判断剧情目标有没有变：同一键只闪现一次（RC-399 用户 11-26 定 B）。
static func story_key(ctx: FlowContext) -> String:
	if ctx == null or OpeningGoal.current(ctx.state) != null:
		return ""
	var story: TextRef = StoryGoal.current(ctx.state)
	if story == null:
		return ""
	return "%s%s" % [story.id, str(story.args)]


## 目标条要高亮的建筑号，与第一行同一来源：剧情下一站优先（主导 11-26：港图与红印优先指剧情）；
## 剧情这一步不认设施（在海上、攒名声等）时，退回高亮委托的下一站。
static func strip_targets(ctx: FlowContext) -> Array[int]:
	var empty: Array[int] = []
	if ctx == null:
		return empty
	if OpeningGoal.current(ctx.state) != null:
		return OpeningGoal.targets(ctx.state)
	if StoryGoal.current(ctx.state) != null:
		var story: Array[int] = StoryGoal.targets(ctx.state)
		if not story.is_empty():
			return story
	return targets(ctx)


## 目标条第一行写的是委托（不是开局目标、也不是剧情下一站；剧情行收起时只看开局目标）。
static func is_task(ctx: FlowContext, with_story: bool = true) -> bool:
	return (
		ctx != null
		and OpeningGoal.current(ctx.state) == null
		and (not with_story or StoryGoal.current(ctx.state) == null)
		and current(ctx) != null
	)


## 目标条文案；没有委托时为 null。有下一站时写“委托·种类：去某港某设施”，否则只写种类。
static func current(ctx: FlowContext) -> TextRef:
	if ctx == null or ctx.state == null or ctx.data == null:
		return null
	var task: Dictionary = TaskRules.current(ctx.state)
	var mode: int = task["mode"]
	if mode == 0:
		return null
	var kind: TextRef = CurrentTaskText.kind(mode)
	var stop: Dictionary = next_stop(ctx, task)
	if stop.is_empty():
		return TextRef.ui("goal.task", [kind])
	var back: TextRef = return_place(ctx, task, stop)
	if back != null:
		return TextRef.ui("goal.task.back", [kind, back])
	var port: int = stop["port"]
	var building: int = stop["building"]
	var place: TextRef = TextRef.ui("goal.place.%d" % building, [TaskUi.port(ctx, port)])
	return TextRef.ui("goal.task.to", [kind, place])


## 目标条和情报页共用返程条件、设施和动作。
static func return_place(ctx: FlowContext, task: Dictionary, stop: Dictionary) -> TextRef:
	var mode: int = task["mode"]
	var returning: bool = task.get("delivered", false)
	if mode == PIRATE_MODE:
		returning = task.get("pirates", 1) <= 0
	if mode == DEBT_MODE:
		returning = task["section"] >= 1 and not task.get("active", false)
	if not returning or stop.is_empty():
		return null
	var port: int = stop["port"]
	var place: TextRef = TextRef.ui("goal.place.%d" % stop["building"], [TaskUi.port(ctx, port)])
	return TextRef.ui("goal.reward" if mode <= DEBT_MODE else "goal.report", [place])


## 当前港就是下一站时，海港地图与城市里要高亮的建筑号；否则为空。
static func targets(ctx: FlowContext) -> Array[int]:
	var result: Array[int] = []
	if ctx == null or ctx.state == null or ctx.data == null:
		return result
	var stop: Dictionary = next_stop(ctx, TaskRules.current(ctx.state))
	if not stop.is_empty() and stop["port"] == ctx.state.world.current_port_id:
		result.append(stop["building"])
	return result


## 下一站 {"port": 港口 ID, "building": 建筑号}；定不下来时为空字典。
## 运货第 0 节去 v16 交易所装货、之后去 v17 交易所交货；采购在 v16 交易所；送信、剿海盗回商会（剿海盗打完才算）；
## 讨债第 0 节去 13 号港银行接手，第 1 节欠债人在哪儿读不出，不给；递信、缔约去 v18 国首都王宫；其余王宫委托回母港王宫。
static func next_stop(ctx: FlowContext, task: Dictionary) -> Dictionary:
	var mode: int = task.get("mode", 0)
	var section: int = task.get("section", 0)
	var delivered: bool = task.get("delivered", false)
	if mode == 12 and section == 2 and not delivered:
		return {}
	match mode:
		1:
			var key: String = "pickup" if section == 0 or delivered else "port"
			return _original(ctx, task, key, MARKET)
		2:
			return _original(ctx, task, "port", MARKET)
		3:
			return _original(ctx, task, "origin" if delivered else "port", GUILD)
		PIRATE_MODE:
			return _original(ctx, task, "port", GUILD) if task.get("pirates", 1) <= 0 else {}
		DEBT_MODE:
			return (
				_stop(TaskNativeFlow.original(ctx, "port", DEBT_PORT), BANK)
				if section == 0 or not task.get("active", false)
				else {}
			)
		7, 8 when not delivered:
			var nation: int = task.get("nation", -1)
			if nation < 0 or nation >= ctx.state.nations.size():
				return {}
			return _stop(ctx.state.nations[nation].capital_port_id, PALACE)
	if mode > DEBT_MODE:
		var fleet: Fleet = ctx.state.player_fleet()
		return _stop(fleet.home_port_id if fleet != null else -1, PALACE)
	return {}


static func _original(ctx: FlowContext, task: Dictionary, key: String, building: int) -> Dictionary:
	if not task.has(key):
		return {}
	var port: int = task[key]
	return _stop(TaskNativeFlow.original(ctx, "port", port), building)


static func _stop(port: int, building: int) -> Dictionary:
	return {} if port < 0 else {"port": port, "building": building}
