# 开局引导乙（用户 10-26 选定）：左上角“目标”条按剧情阶段给出下一步，第一次出港后收起。
# 只读：按主角与剧情状态查表，返回现代新增的提示文案（ui:goal.*），不改规则、不推进剧情。
# 表项按顺序匹配，第一条满足的生效；都不满足（含已出港后的阶段）时不显示。
# “去港务所出航”（text 为 sail）只在港内生效：出港当帧剧情还没推进（要到出港第 1 天事件），
# 海上改由 StoryGoal 写推进后的那一步（RC-399 复测，11-28）。
# 条件与措辞由线 2 按原版剧情条件核对（见 docs/architecture/new-game-flow.md 开局引导一节）。
class_name OpeningGoal
extends RefCounted

## 主角人物 id → 表项列表（测试可替换 goals）。每项：
## - "phase"：story.personal_phase 写成“章.步”（如 "0.0"），必填；
## - "flags"：{旗标名: 期望真假}，可选，按 StoryVars(personal) 读；
## - "at_least"：{变量名: 下限}，可选；
## - "port"：当前所在港口 id（world.current_port_id），可选；用于“剧情已进下一章、但还没离港”这一段，
##   从这个港出过航就不再显示，回港也不再挂着同一条目标（RC-241，依据航海日志）；
## - "text"：文案键后缀，显示 ui:goal.<text>；
## - "to"：目标设施的建筑号（FacilityMenuFlow.BUILDINGS 的下标），海港地图高亮用；注意 7 是府邸（学者/收藏家
##   那扇门，剧情里的公爵府、司令部），5 才是王宫。建筑号按 docs/research/opening-departure-gates.md 与 route_*.json；
## - "to_port"：设施所在港，缺省是本主角开局港（HOME_PORTS）；不在这个港时不高亮；
## - "visited"：{建筑号: 旗标名}，可选；旗标已置位的设施算走过，不再高亮。
## 分段依据线 2《六位主角开局到第一次出港》（2026-10-26，原版 SNR1..6 第 0 章事件）。
## 若昂的先后按港务所提示顺序：造船厂 → 主教 → 酒馆 → 公爵夫人 → 会计；只有见公爵必须最先。
const GOALS: Dictionary[int, Array] = {
	0:
	[
		{"phase": "0.0", "flags": {"flag_0": false}, "text": "joao.duke", "to": [7]},
		{"phase": "0.0", "flags": {"flag_3": false}, "text": "joao.ship", "to": [2]},
		{"phase": "0.0", "flags": {"flag_2": false}, "text": "joao.bishop", "to": [10]},
		{"phase": "0.0", "flags": {"flag_5": false}, "text": "joao.carlotta", "to": [1]},
		{"phase": "0.0", "flags": {"flag_1": false}, "text": "joao.duchess", "to": [7]},
		{"phase": "0.0", "flags": {"flag_10": false}, "text": "joao.accountant", "to": [3]},
		{"phase": "0.0", "text": "sail", "to": [3]},
	],
	1:
	[
		{"phase": "0.0", "flags": {"flag_0": false}, "text": "catalina.hq", "to": [7]},
		{"phase": "0.0", "flags": {"flag_4": false}, "text": "catalina.pub", "to": [1]},
		{"phase": "0.0", "text": "catalina.request", "to": [7]},
		{"phase": "0.1", "flags": {"flag_5": false}, "text": "catalina.plans", "to": [1]},
		{"phase": "0.1", "text": "catalina.harbor", "to": [3]},
		{"phase": "0.2", "text": "sail", "to": [3]},
	],
	2:
	[
		{"phase": "0.0", "flags": {"flag_0": false}, "text": "otto.king", "to": [5]},
		{"phase": "0.0", "flags": {"flag_1": false}, "text": "otto.ship", "to": [2]},
		{"phase": "0.0", "flags": {"flag_2": false}, "text": "otto.matthew", "to": [3]},
		{"phase": "0.0", "text": "otto.pub", "to": [1]},
		{"phase": "0.1", "text": "sail", "to": [3]},
	],
	3:
	[
		{"phase": "0.0", "text": "ernst.mercator", "to": [7]},
		{"phase": "0.1", "text": "ernst.harbor", "to": [3]},
		# RC-136：SNR4 进阿姆斯特丹（33）港务所即 f1 进 1.0，此时还没出港。
		{"phase": "1.0", "port": 33, "text": "sail", "to": [3]},
	],
	4:
	[
		{"phase": "0.0", "flags": {"flag_0": false}, "text": "pieter.harbor", "to": [3]},
		{"phase": "0.0", "text": "pieter.cameron", "to": [1]},
		{
			"phase": "0.1",
			"flags": {"flag_0": false},
			"text": "pieter.lisbon",
			"to": [7],
			"to_port": 0
		},
		{"phase": "0.1", "text": "pieter.lisbon_harbor", "to": [3], "to_port": 0},
		# RC-136：SNR5 里斯本（0）港务所事件 20A 末句“我们就到亚历山大港去看看吧”后 f1 进 1.0。
		# 1.0 的推进条件是序号 ≥42 的港口酒馆且现金 ≥1 万（事件 45F），不是到亚历山大；只在离开里斯本前提示。
		# 主导 11-26：文案改写真实条件（键名沿用 pieter.alexandria），离港后由 StoryGoal 接手。
		{"phase": "1.0", "port": 0, "text": "pieter.alexandria", "to": [3]},
	],
	5:
	[
		{"phase": "0.0", "text": "alan.sadam", "to": [2]},
		{
			"phase": "0.1",
			"text": "alan.rounds",
			"to": [1, 3, 8],
			"visited": {1: "flag_0", 3: "flag_1", 8: "flag_2"}
		},
		{"phase": "0.2", "flags": {"flag_3": false}, "text": "alan.ship", "to": [2]},
		{"phase": "0.2", "text": "sail", "to": [3]},
	],
}

## 主角人物 id → 开局港（与 tests/scenarios/route_*.json 开局一致）。
const HOME_PORTS: Dictionary[int, int] = {0: 0, 1: 1, 2: 29, 3: 33, 4: 8, 5: 2}

static var goals: Dictionary[int, Array] = GOALS


## 当前主角此刻的目标文案；没有时返回 null（不显示目标条）。
static func current(state: GameState) -> TextRef:
	var entry: Dictionary = _entry(state)
	if entry.is_empty():
		return null
	return TextRef.ui("goal.%s" % entry["text"])


## 此刻该在当前港海港地图上高亮的建筑号；目标不在本港、没有对应设施时为空。
static func targets(state: GameState) -> Array[int]:
	var result: Array[int] = []
	var entry: Dictionary = _entry(state)
	if entry.is_empty():
		return result
	var port: int = entry.get("to_port", HOME_PORTS.get(state.player.hero_id, -1))
	if port != state.world.current_port_id:
		return result
	var vars: StoryVars = StoryVars.new(state.story, "personal")
	var visited: Dictionary = entry.get("visited", {})
	var buildings: Array = entry.get("to", [])
	for building: int in buildings:
		var flag: String = visited.get(building, "")
		if flag.is_empty() or not vars.flag(flag):
			result.append(building)
	return result


static func phase_text(phase: int) -> String:
	return "%d.%d" % [phase & 255, phase >> 8]


## 在海上，而开局表按港内看正停在“去港务所出航”：已出港、剧情还没到出港第 1 天事件（StoryGoal 接手）。
static func sailing_at_sea(state: GameState) -> bool:
	if state == null or state.story == null or state.world.current_port_id >= 0:
		return false
	var entry: Dictionary = _entry(state, true)
	return entry.get("text", "") == "sail"


## 第一条满足的表项；没有时返回空字典。ignore_sea 为真时出航条目在海上也算满足（只供 sailing_at_sea）。
static func _entry(state: GameState, ignore_sea: bool = false) -> Dictionary:
	if state == null or state.story == null:
		return {}
	var entries: Array = goals.get(state.player.hero_id, [])
	var phase: String = phase_text(state.story.personal_phase)
	var vars: StoryVars = StoryVars.new(state.story, "personal")
	var port_id: int = state.world.current_port_id
	for entry: Dictionary in entries:
		if _matches(entry, phase, vars, port_id, ignore_sea) and not _sailed_from(state, entry):
			return entry
	return {}


## RC-241：表项限定的港已有出航记录。日志满 48 条时最早的记录可能已被挤掉，按已出过航算。
static func _sailed_from(state: GameState, entry: Dictionary) -> bool:
	if not entry.has("port"):
		return false
	if state.voyage_log.size() >= VoyageLogRules.CAPACITY:
		return true
	var port: int = entry["port"]
	for record: VoyageLogEntry in state.voyage_log:
		if record.kind == VoyageLogRules.KIND_DEPARTURE and record.detail == port:
			return true
	return false


static func _matches(
	entry: Dictionary, phase: String, vars: StoryVars, port_id: int, ignore_sea: bool = false
) -> bool:
	if entry.get("phase", "") != phase:
		return false
	if entry.get("text", "") == "sail" and port_id < 0 and not ignore_sea:
		return false
	if entry.has("port"):
		var port: int = entry["port"]
		if port != port_id:
			return false
	var flags: Dictionary = entry.get("flags", {})
	for name: String in flags:
		var expected: bool = flags[name]
		if vars.flag(name) != expected:
			return false
	var minimums: Dictionary = entry.get("at_least", {})
	for name: String in minimums:
		var value: int = vars.read(name)
		var floor_value: int = minimums[name]
		if value < floor_value:
			return false
	return true
