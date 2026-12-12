# 测试适配器每步让出一帧，错误可退出而不会困在同步菜单循环。
class_name ScenarioInteraction
extends ScriptedInteraction
signal before_answer(index: int, expected: String)
var answer_index: int = 0
var text_observer: Callable
## 录制的末尾城市取消是测试边界；不再依赖产品流程把普通取消当退出。
var recording_end: Callable
var tree: SceneTree
## 性能夹具用（tests/perf/scene_frame_bench.gd）：应答前可在此停留测帧，参数为期望键；不改应答内容。
var hold: Callable
## 修复录制（NEWKOUKAI2_SCENARIO_REPAIR=输出 JSON 路径）：随机序列按原版改变后重录用。
## 纯文本确认按实际插入或丢弃，其余应答必须原样对上，遇到选择分叉就停下，由人决定。
var repair_path: String = OS.get_environment("NEWKOUKAI2_SCENARIO_REPAIR")
var repaired: Array[Dictionary] = []
## 旧应答序号 -> 新应答序号；检查点按它对齐。
var repair_map: Dictionary = {}
## 新序号 -> 该步应答前的状态摘要。
var repair_digests: Dictionary = {}
var repair_consumed: int = 0
## 可选策略表（NEWKOUKAI2_SCENARIO_REPAIR_POLICY=JSON 路径，键为应答键）：实际出现录制中没有的输入时按表插入。
var repair_policy: Dictionary = _load_policy(
	OS.get_environment("NEWKOUKAI2_SCENARIO_REPAIR_POLICY")
)
## 逃脱机器人（NEWKOUKAI2_SCENARIO_REPAIR_ESCAPE=1）：海战里录制对不上时，往远离敌舰、靠近边缘的方向开，
## 能撤退时才接录制里的撤退。只用于重录，产出的应答随后冻结进场景。
var repair_escape: bool = OS.get_environment("NEWKOUKAI2_SCENARIO_REPAIR_ESCAPE") != ""
## 靠港自动驾驶（NEWKOUKAI2_SCENARIO_REPAIR_PILOT=1）：录制的海上移动全部丢弃，每步按绕开陆地的最短路
## 开往该段目标港，进入靠港范围就申请靠港。只用于重录；目标港由运行器从场景检查点的 port 字段推出。
var repair_pilot_enabled: bool = OS.get_environment("NEWKOUKAI2_SCENARIO_REPAIR_PILOT") != ""
## 按段的目标港号；由运行器填写，读不到就报错。
var repair_pilot: Array[int] = []
## 运行器提供：返回当前 FlowContext。
var flow_context: Callable
## 运行器提供：返回当前 BattleState，没有战斗时为 null。
var battle_state: Callable
## 运行器转发的最近一次 combat.move_preview。
var move_preview: Dictionary = {}
var _battle_spec: BattleInputSpec
var _tried_steps: Array[int] = []
var _tried_count: int = -1
var _pilot_leg: int = 0


func _init(answers: Array[Dictionary], failure: Callable, scene_tree: SceneTree) -> void:
	super(answers, failure)
	tree = scene_tree


func step(expected: String) -> void:
	before_answer.emit(answer_index, expected)
	answer_index += 1
	if hold.is_valid():
		await hold.call(expected)
	await tree.process_frame


func choose(menu: MenuSpec) -> Choice:
	observe(menu.title)
	for option: MenuOption in menu.options:
		observe(option.label)
	await step(String(menu.id))
	return await super.choose(menu)


func confirm(question: TextRef) -> Choice:
	observe(question)
	await step("confirm:" + String(question.id))
	return await super.confirm(question)


func input_number(prompt: TextRef, minimum: int, maximum: int) -> Choice:
	observe(prompt)
	await step("input_number:" + String(prompt.id))
	return await super.input_number(prompt, minimum, maximum)


func input_name(prompt: TextRef, max_cells: int, initial: TextRef = null) -> Choice:
	observe(prompt)
	await step("input_name:" + String(prompt.id))
	return await super.input_name(prompt, max_cells, initial)


func show_text(ref: TextRef) -> Choice:
	observe(ref)
	await step("show_text:" + String(ref.id))
	return await super.show_text(ref)


func append_text(ref: TextRef) -> void:
	observe(ref)
	super.append_text(ref)


func wait_continue(page: Array[TextRef]) -> Choice:
	var key: String = "continue"
	if not page.is_empty():
		var last: TextRef = page.back()
		key = "show_text:" + String(last.id)
	await step(key)
	return await super.wait_continue(page)


func city_input() -> CityCommand:
	await step("city_input")
	var command: CityCommand = await super.city_input()
	if command.cancelled and remaining() == 0 and recording_end.is_valid():
		recording_end.call()
	return command


func sea_input() -> SeaCommand:
	await step("sea_input")
	return await super.sea_input()


func pick_on_map(spec: MapPickSpec) -> Choice:
	await step("pick_on_map:" + String(spec.id))
	return await super.pick_on_map(spec)


func battle_input(spec: BattleInputSpec) -> BattleCommand:
	_battle_spec = spec
	await step("battle_input:" + String(spec.id))
	return await super.battle_input(spec)


func duel_input(spec: DuelInputSpec) -> DuelCommand:
	await step("duel_input:" + String(spec.id))
	return await super.duel_input(spec)


## RC-345：名单（PickListSpec）等无标题菜单的 title 为空，空引用不交给文字检查（游戏界面对空标题本就判空）。
func observe(ref: TextRef) -> void:
	if ref != null and text_observer.is_valid():
		text_observer.call(ref)


func _next(expected: String) -> Dictionary:
	if repair_path.is_empty():
		return await super._next(expected)
	while not _answers.is_empty():
		var recorded: Dictionary = _answers[0]
		var key: String = recorded.get("expect", "")
		if repair_pilot_enabled and expected == "sea_input":
			if key == "sea_input":
				_drop_recorded(key)
				continue
			var steer: Dictionary = _pilot_answer()
			print("SCENARIO_REPAIR pilot %d %s" % [repaired.size(), steer])
			repaired.append(steer)
			return steer
		if expected == "confirm:ui:voyage.enter_port":
			_pilot_leg += 1
		if _escape_applies(expected, recorded):
			var escape: Dictionary = _escape_answer(expected)
			print("SCENARIO_REPAIR escape %d %s %s" % [repaired.size(), expected, escape])
			repaired.append(escape)
			return escape
		if key == expected:
			_answers.pop_front()
			repair_map[repair_consumed] = repaired.size()
			repair_consumed += 1
			repaired.append(recorded)
			return recorded
		if _cancelled_pick(recorded):
			_drop_recorded(key)
			continue
		if repair_policy.has(expected) or _passive(expected):
			var inserted: Dictionary = {"expect": expected, "choose": 0}
			var rule: Dictionary = repair_policy.get(expected, {})
			inserted.merge(rule, true)
			print("SCENARIO_REPAIR insert %d %s" % [repaired.size(), expected])
			repaired.append(inserted)
			return inserted
		if _passive(key) or repair_policy.has(key) or (repair_pilot_enabled and key == "sea_input"):
			_drop_recorded(key)
			continue
		break
	var pending: String = "<空>" if _answers.is_empty() else str(_answers[0].get("expect"))
	_fail("修复录制停在选择分叉：录制 %s，实际 %s" % [pending, expected])
	return {"cancelled": true}


## 已取消的选目标不产生动作；随机改变后目标不在射程、这一步不出现时可以丢弃。
static func _cancelled_pick(recorded: Dictionary) -> bool:
	return (
		str(recorded.get("expect", "")).begins_with("pick_on_map:")
		and recorded.get("cancelled", false)
	)


static func _load_policy(path: String) -> Dictionary:
	if path.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	if parsed is Dictionary:
		return parsed
	return {}


static func _passive(key: String) -> bool:
	return key == "continue" or key.begins_with("show_text:")


func _escape_applies(expected: String, recorded: Dictionary) -> bool:
	if not repair_escape or _battle_spec == null or not expected.begins_with("battle_input:"):
		return false
	if expected != recorded.get("expect", ""):
		return true
	# 录制的撤退要等撤退真的可用（在边缘）才消耗。
	return recorded.get("action", "") == "retreat" and not _battle_spec.options[7].enabled


func _escape_answer(expected: String) -> Dictionary:
	var answer: Dictionary = {"expect": expected, "cancelled": false, "choose": 0}
	match _battle_spec.id:
		&"combat.command":
			answer["action"] = "retreat" if _battle_spec.options[7].enabled else "move"
		&"combat.move":
			var count: int = move_preview.get("count", 0)
			if count != _tried_count:
				_tried_count = count
				_tried_steps.clear()
			var facing: int = move_preview.get("direction", 0)
			var point: Vector2i = move_preview.get("point", Vector2i.ZERO)
			var best: int = -1
			for candidate: int in [(facing + 5) % 6, facing, (facing + 1) % 6]:
				if candidate in _tried_steps:
					continue
				if best < 0 or _escape_score(point, candidate) > _escape_score(point, best):
					best = candidate
			if best < 0 or count >= 10:
				answer["action"] = "commit"
			else:
				_tried_steps.append(best)
				answer["action"] = "step"
				answer["choose"] = best
		&"combat.turn":
			var here: Vector2i = move_preview.get("point", Vector2i.ZERO)
			var first: int = _battle_spec.options[0].value
			var second: int = _battle_spec.options[1].value
			answer["choose"] = (
				first if _escape_score(here, first) >= _escape_score(here, second) else second
			)
	return answer


## 离最近可行动敌舰越远越好（6 格以上不再加分），其次离地图边缘越近越好。
func _escape_score(point: Vector2i, direction: int) -> int:
	var next: Vector2i = CombatGeometry.neighbor(point, direction)
	var battle: BattleState = battle_state.call() if battle_state.is_valid() else null
	var nearest: int = 6
	if battle != null:
		var own: int = -1
		for side: BattleSide in battle.sides:
			for unit: BattleUnit in side.units:
				if unit.id() == _battle_spec.unit_uid:
					own = side.index
		for side: BattleSide in battle.sides:
			if own < 0 or side.index % 2 == own % 2:
				continue
			for unit: BattleUnit in side.units:
				if unit.can_act():
					nearest = mini(nearest, CombatGeometry.distance(next, unit.position))
	var edge: int = mini(mini(next.x, 51 - next.x), mini(next.y, 47 - next.y))
	return nearest * 100 - edge


## 当前段目标港：已在靠港范围内就申请靠港，否则取最短路第一步的航向。
func _pilot_answer() -> Dictionary:
	var ctx: FlowContext = flow_context.call()
	if _pilot_leg >= repair_pilot.size():
		_fail("靠港自动驾驶：第 %d 段没有目标港（检查点缺 port）" % _pilot_leg)
		return {"expect": "sea_input", "cancelled": true}
	var target: PortDef = ctx.data.port(repair_pilot[_pilot_leg])
	var goal: Vector2i = Vector2i(target.world_x, target.world_y)
	var fleet: Fleet = ctx.state.player_fleet()
	var start: Vector2i = Vector2i(fleet.world_x, fleet.world_y)
	if (goal - start) in ArrivalRules.PORT_NEIGHBORS:
		return {"expect": "sea_input", "action": "port_call", "cancelled": false, "choose": 0}
	var map: WorldMapDef = ctx.data.world_map()
	var first: Dictionary = {start: -1}
	var queue: Array[Vector2i] = [start]
	var heading: int = -1
	while not queue.is_empty() and heading < 0:
		var point: Vector2i = queue.pop_front()
		for direction: int in 8:
			var next: Vector2i = point + MoveRules.VECTORS[direction]
			if first.has(next) or (next - start).abs().x > 60 or (next - start).abs().y > 60:
				continue
			if not MoveRules.passable(map, next):
				continue
			var origin: int = direction
			if point != start:
				origin = first[point]
			first[next] = origin
			if (goal - next) in ArrivalRules.PORT_NEIGHBORS:
				heading = origin
				break
			queue.append(next)
	if heading < 0:
		var delta: Vector2i = (goal - start).sign()
		heading = MoveRules.VECTORS.find(delta)
	return {"expect": "sea_input", "action": "move", "cancelled": false, "choose": maxi(heading, 0)}


## 丢弃一条录制；检查点若落在它之前，对齐到新序列里紧接着的下一条应答。
func _drop_recorded(key: String) -> void:
	print("SCENARIO_REPAIR drop %d %s" % [repair_consumed, key])
	repair_map[repair_consumed] = repaired.size()
	_answers.pop_front()
	repair_consumed += 1
