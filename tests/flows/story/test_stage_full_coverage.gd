# 需求：REQ-M09-VM   验收：无（C4 剧情演出统一解析，覆盖全部剧本）
# 11-10 整体改进规划 C4：每一句剧情台词（C8）都要解析出确定的说话人、立绘、名牌。
# 做法：按窗口栈（C0/C3/C4/C5）与头像指令（CC/CD）静态走遍每个事件的控制流，求出每句可能的
# “当前窗口 + 该窗口头像”，逐一交给 StageResolver。CD 取变量头像时，按同剧本里给该变量赋过的字面值逐个试。
# 有头像却认不出是谁（UNKNOWN）的句子必须为零：11-11 线 3 已核定盘点出的 101 句并回填说话人表；
# 旁白位只有〔署名〕的句子按署名挂名牌，算解析成功。以后新增剧本出现 UNKNOWN，清单交线 3 核。
extends GutTest

const NONE: int = -1
const MAX_STATES_PER_NODE: int = 64

var _data: GameData
var _service: StoryService


func before_all() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		return
	_data = GameData.load_from(root)
	_service = StoryCatalog.load_from(root, _data)


func test_stage_tables_are_built_into_data() -> void:
	if not _ready_or_pending():
		return
	assert_false(_service.stage.tables.events.is_empty(), "事件说话人表已进数据目录")
	assert_false(_service.stage.tables.defaults.is_empty(), "剧本默认表已进数据目录")
	assert_false(_service.stage.tables.overrides.is_empty(), "逐句换人表已进数据目录")
	var alone: StageTables = StageTables.load_from(OS.get_environment("NEWKOUKAI2_DATA"))
	assert_eq(alone.overrides, _service.stage.tables.overrides, "只装说话人表也读得到同一份")
	assert_true(StageTables.load_from("").is_empty(), "没有数据目录时是空表")


func test_every_story_line_resolves_to_one_cue() -> void:
	if not _ready_or_pending():
		return
	var lines: int = 0
	var ambiguous: Array[String] = []
	var unresolved: Dictionary[String, bool] = {}
	var problems: Array[String] = []
	var kinds: Dictionary[String, int] = {}
	for item: Dictionary in _service.scripts:
		if item["pack"] != "original":
			continue
		var script: Dictionary = item["script"]
		var hero: int = item["hero_id"]
		var state: GameState = GameState.new_game(_data, maxi(hero, 0))
		state.player.hero_id = maxi(hero, 0)
		var script_nodes: Dictionary = script["nodes"]
		var literals: Dictionary = _variable_literals(script_nodes)
		var found: Dictionary = _walk(script, literals)
		for node_id: String in found:
			var record: Dictionary = found[node_id]
			var states: Dictionary = record["states"]
			lines += 1
			if not _single_speaker(states):
				ambiguous.append("%s %s" % [node_id, str(states.keys())])
			for pair: Vector3i in states:
				var text_id: String = record["text_id"]
				var record_event: String = record["event"]
				var cue: StageCue = _service.stage.story_line(
					state, _data, record_event, pair.x, pair.y, text_id, _raw(text_id)
				)
				var label: String = StageCue.Kind.keys()[cue.kind]
				kinds[label] = kinds.get(label, 0) + 1
				var problem: String = _check(cue, pair)
				if not problem.is_empty():
					problems.append("%s %s：%s" % [text_id, cue.summary(), problem])
				if cue.kind == StageCue.Kind.UNKNOWN:
					unresolved[text_id] = true
	gut.p("C4 全剧本：%d 句；按种类 %s" % [lines, str(kinds)])
	assert_gt(lines, 4000, "走到全部剧本的台词")
	assert_eq(ambiguous, [] as Array[String], "每句的窗口与头像唯一")
	assert_eq(problems, [] as Array[String], "解析结果自洽")
	var actual: Array[String] = []
	actual.assign(unresolved.keys())
	actual.sort()
	assert_eq(actual, [] as Array[String], "没有认不出说话人的句子（有就交线 3 核）")


## 时段只有一份映射：五种调色选择 → 三档。
func test_daypart_maps_every_palette_period() -> void:
	assert_eq(StageResolver.daypart(Vector2i(ScenePaletteRules.NIGHT, 0)), &"night")
	assert_eq(StageResolver.daypart(Vector2i(ScenePaletteRules.MORNING, 0)), &"day")
	assert_eq(StageResolver.daypart(Vector2i(ScenePaletteRules.DAY, 0)), &"day")
	assert_eq(StageResolver.daypart(Vector2i(ScenePaletteRules.DAY, 1)), &"day")
	assert_eq(StageResolver.daypart(Vector2i(ScenePaletteRules.EVENING, 0)), &"dusk")
	assert_eq(StageResolver.daypart(Vector2i(ScenePaletteRules.FOG, 0)), &"day")
	for clock: int in range(0, 72):
		var period: StringName = StageResolver.daypart(ScenePaletteRules.select(clock, false, 0))
		assert_true(period in [&"day", &"dusk", &"night"], "钟点 %d 有确定时段" % clock)


func _ready_or_pending() -> bool:
	if _data == null or _service == null:
		pending("本机原版转换数据未配置")
		return false
	return true


## 每种说话人必须带齐的东西。
func _check(cue: StageCue, pair: Vector3i) -> String:
	match cue.kind:
		StageCue.Kind.NARRATION:
			if cue.face >= 0 or cue.has_name():
				return "旁白不该有头像或名牌"
		StageCue.Kind.HERO, StageCue.Kind.PERSON, StageCue.Kind.NOTABLE, StageCue.Kind.WAITRESS:
			if cue.id < 0 or cue.name == null:
				return "认出的人缺 id 或名字"
		StageCue.Kind.NAMED:
			if cue.name == null and not cue.signed:
				return "具名配角缺名字"
		StageCue.Kind.TITLE:
			if cue.name == null or cue.face >= 0:
				return "称呼应只挂名牌"
	if cue.kind != StageCue.Kind.TITLE and cue.kind != StageCue.Kind.NARRATION:
		if pair.y >= 0 and cue.face < 0:
			return "原版画了头像却丢了"
	return ""


## 窗口唯一；头像要么唯一，要么全部来自 CD 变量（王室任务按国家取君主，逐个值都要认得出）。
static func _single_speaker(states: Dictionary) -> bool:
	if states.size() == 1:
		return true
	var window: int = NONE
	for key: Vector3i in states:
		if key.z != 1:
			return false
		if window != NONE and key.x != window:
			return false
		window = key.x
	return true


func _raw(text_id: String) -> String:
	var entry: Variant = _service.runner.text_entries.get(text_id)
	if entry is Dictionary:
		var row: Dictionary = entry
		if row.get("text") is String:
			return row["text"]
	return ""


## 变量名 → 同剧本里赋过的字面值（CD 取变量头像时逐个试）。
func _variable_literals(nodes: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for node_id: String in nodes:
		var node: Dictionary = nodes[node_id]
		if node.get("op") != "assign":
			continue
		var target: Variant = node.get("target")
		var value: Variant = node.get("value")
		if not target is Dictionary or not value is Dictionary:
			continue
		var target_row: Dictionary = target
		var value_row: Dictionary = value
		if target_row.get("kind") != "variable" or value_row.get("kind") != "literal":
			continue
		var name: String = target_row["name"]
		var values: Dictionary = result.get(name, {})
		values[_int(value_row["value"])] = true
		result[name] = values
	return result


## 返回 C8 节点 → {event, text_id, states: {Vector3i(窗口, 头像, 是否变量头像): true}}。
func _walk(script: Dictionary, literals: Dictionary) -> Dictionary:
	var nodes: Dictionary = script["nodes"]
	var found: Dictionary = {}
	for entry: Dictionary in script["entries"]:
		var entry_id: String = entry["id"]
		var event_key: String = StageResolver.event_key(entry_id)
		var seen: Dictionary = {}
		var work: Array = [[entry["start"], NONE, [] as Array[int], {}]]
		while not work.is_empty():
			var item: Array = work.pop_back()
			var node_id: String = item[0]
			var current: int = item[1]
			var stack: Array[int] = item[2]
			var faces: Dictionary = item[3]
			var key: String = "%d|%s|%s" % [current, str(stack), str(_sorted(faces))]
			var visited: Dictionary = seen.get(node_id, {})
			if visited.has(key) or visited.size() >= MAX_STATES_PER_NODE:
				continue
			visited[key] = true
			seen[node_id] = visited
			var node: Dictionary = nodes[node_id]
			var next_states: Array = [[current, stack, faces]]
			if node.get("op") == "native":
				next_states = _step(
					node, current, stack, faces, literals, event_key, found, node_id
				)
			for successor: Variant in node["successors"]:
				for next: Array in next_states:
					work.append([successor, next[0], next[1], next[2]])
	return found


func _step(
	node: Dictionary,
	current: int,
	stack: Array[int],
	faces: Dictionary,
	literals: Dictionary,
	event_key: String,
	found: Dictionary,
	node_id: String
) -> Array:
	var args: Dictionary = node.get("args", {})
	var stack_next: Array[int] = stack.duplicate()
	var faces_next: Dictionary = faces.duplicate()
	var current_next: int = current
	var command: String = str(node["command"])
	match command:
		"c0":
			var slot: int = _int(args.get("presentation"))
			if slot >= 0 and slot < StoryWindowStack.SLOT_COUNT:
				current_next = slot
				if slot not in stack_next and stack_next.size() < StoryWindowStack.MAX_DEPTH:
					stack_next.append(slot)
		"c5":
			var chosen: int = _int(args.get("presentation"))
			if chosen in stack_next:
				current_next = chosen
		"c3":
			if not stack_next.is_empty():
				faces_next.erase(stack_next.pop_back())
			current_next = stack_next.back() if not stack_next.is_empty() else NONE
		"c4":
			stack_next.clear()
			faces_next.clear()
			current_next = NONE
		"cc":
			if current_next != NONE:
				faces_next[current_next] = _int(args.get("value"))
		"cd":
			if current_next != NONE:
				var source: Variant = args.get("value")
				var name: String = ""
				if source is Dictionary:
					var source_row: Dictionary = source
					name = str(source_row.get("name", ""))
				var values: Dictionary = literals.get(name, {})
				var branches: Array = []
				for value: int in values:
					var branch: Dictionary = faces_next.duplicate()
					branch[current_next] = -2 - value  # 负数编码：变量头像（-2 - 值）
					branches.append([current_next, stack_next, branch])
				if not branches.is_empty():
					return branches
		"c8":
			var text_id: String = str(args.get("text_id", ""))
			var record: Dictionary = found.get(
				node_id, {"event": event_key, "text_id": text_id, "states": {}}
			)
			var states: Dictionary = record["states"]
			var face: int = faces_next.get(current_next, NONE) if current_next != NONE else NONE
			var variable: int = 0
			if face <= -2:
				face = -2 - face
				variable = 1
			states[Vector3i(current_next, face, variable)] = true
			found[node_id] = record
	return [[current_next, stack_next, faces_next]]


static func _sorted(faces: Dictionary) -> Array:
	var keys: Array = faces.keys()
	keys.sort()
	var result: Array = []
	for key: Variant in keys:
		result.append([key, faces[key]])
	return result


static func _int(value: Variant) -> int:
	if value is int:
		var whole: int = value
		return whole
	if value is float:
		var real: float = value
		return roundi(real)
	return NONE
