# M6-A T2（#231）：路线推进器的应答策略。只回答规则提出的问题，不读写状态、不抽随机。
# 选择与确认按“步骤覆盖 → 主角策略 → 默认”取值，每次作答都记入决策日志，进入回归摘要。
class_name RouteInteraction
extends Interaction

# 终止屏障，永不发出；quit 生效前不能把取消交回忙循环。
signal aborted

## 船队数量变化日志取证时保留的最近文字条数。
const RECENT_TEXTS: int = 8
## 航行版允许默认作答（确认默认“是”）的界面提示键，见 strict_prompts。12-08 六条航行场景整理：
## 都是确认买卖、入港、开局、存档一类“照常答是”的问句。数字输入没有可默认的，一律要有人作答。
const KNOWN_DEFAULTS: Array[String] = [
	"confirm:ui:combat.spoils.capture_done",
	# 丢弃分不完的战利品货：场景作答里放弃分货（combat.cargo.ship -1）后才问，答“否”会回到分货死循环；路线不依赖战利品货。
	"confirm:ui:combat.spoils.cargo_left",
	# 酒馆气氛低（<30）时问是否仍招募：推进器已决定要招人，答“否”只会少招、船员不足低速出港。
	"confirm:ui:facility.say.pub.recruit_confirm",
	"confirm:ui:harbor.confirm",
	"confirm:ui:new_game.hero_confirm",
	"confirm:ui:new_game.name_confirm",
	"confirm:ui:pub.confirm",
	# 写入空存档槽：推进器的战前存档（重打用）写在场景隔离的 user 目录，答“是”才有档可读回。
	"confirm:ui:save.new_confirm",
	"confirm:ui:shipyard.confirm",
	"confirm:ui:shipyard.figurehead_price",
	"confirm:ui:voyage.enter_port",
	"confirm:ui:world.confirm",
]
## 原版文本的确认（键是原版文件里的字节地址，不会改名）：剧情与海战问句沿用默认“是”。
const ORIGINAL_CONFIRM_PREFIX: String = "confirm:dos-zh:"

## 防死循环：所有输入与继续等待共享预算；耗尽即非零退出，不恢复业务协程。
const MAX_DECISIONS: int = 100000

## 海战中玩家旗舰的自动驾驶：由推进器注入，参数为命令规格，返回前由游戏自身 AI 规则行动一次。
var autopilot: Callable
## 海战策略：autopilot 由 AI 规则驾驶旗舰；hold 旗舰原地待机（拖到日落时限）；
## retreat 由推进器按移动规则规划驶向战场边缘并撤离。
var tactic: String = "autopilot"
var retreat: Callable
## 主动单挑路线只通过正常玩家移动与目标选择，不直接调用战斗写者。
var directed: Callable
var directed_pick: Callable
## 航行自然通关（travel = "sail"）时的航海应答；为空则保持旧的传送式推进。
var voyage: RouteVoyage
## 口径 A 纯自然抽样时的成长打法（贸易等设施交互）；为空则不接管。
var growth: RouteGrowth
## 主角策略（整条路线有效）与当前步骤覆盖；键见 key_of_menu / key_of_confirm。
var policy: Dictionary = {}
var step_policy: Dictionary = {}
## 场景答案 "ship_type:N" 的换算（玩家舰队第一艘 N 型船的 uid）。
var ship_of_type: Callable
## 场景答案 "stock_type:N"／"stock_best" 的换算（本港二手库存里第一条 N 型船／最结实的船的槽号）：库存随机生成，按槽号写死会随随机流变化选错船。
var stock_of_type: Callable
## 每次选择/确认的记录：{"key", "value", "entry"}；entry 为当时正在执行的剧情入口。
var decisions: Array[Dictionary] = []
var current_entry: String = ""
## 剧情入口之外的作答归属（设施菜单时为 facility:港口:建筑，否则为空）。
var idle_entry: String = ""
var texts: int = 0
## 最近显示的文字键与参数（只留最近 RECENT_TEXTS 条）。
var recent_texts: Array[String] = []
var unexpected: Array[String] = []
## 航行版（voyage 非空）不许把不认识的数字输入或确认提示落到默认作答（主导 12-08）：
## 某提示键改名后，默认答 0 或“是”会在十几步之后变成假故障（joao 第 61 步解雇问人数被答成 0）。
## 认得的提示：步骤或主角策略写了答案、成长或航海应答接管，或在 KNOWN_DEFAULTS 里登记过默认值可用。
## 其余记 unknown_prompt 并让当步失败（推进器每步检查 unexpected）。
var strict_prompts: bool = false
## 收集模式：只登记不失败（整理 KNOWN_DEFAULTS 时临时打开）。
var collect_prompts: bool = false
## 不认识的提示键 → 次数与第一次出现时的剧情入口（进入路线摘要）。
var unknown_prompts: Dictionary = {}
var _sequence_used: Dictionary = {}
var _control_count: int = 0
var _aborting: bool = false
## RC-156 单件画面：当前要翻到的库存槽（-2 未定）与已翻页数。
var _detail_target: int = -2
var _detail_turns: int = 0


## 所有输入入口先过此门；失败仅记录一次，且所有并发等待者都停在同一屏障。
func _guard() -> void:
	if _aborting or _control_count >= MAX_DECISIONS:
		if not _aborting:
			_aborting = true
			unexpected.append("控制输入达到上限")
			push_error("ROUTE_INPUT_EXHAUSTED: 控制输入达到上限")
			var tree: SceneTree = Engine.get_main_loop() as SceneTree
			if tree != null:
				tree.quit(1)
		await aborted
	_control_count += 1


func key_of_menu(menu: MenuSpec) -> String:
	var key: String = String(menu.id)
	# 剧情 choose 节点共用菜单 ID，以首个选项文字区分。
	if menu.id == &"story.choice" and not menu.options.is_empty():
		key += ":" + String(menu.options[0].label.id)
	return key


static func key_of_confirm(question: TextRef) -> String:
	return "confirm:" + String(question.id)


## 原版消息号作首参的键（如 ui:shipyard.confirm）可写成“键:消息号”单独作答，没写时回落到键本身。
func _coded(key: String, ref: TextRef) -> String:
	if ref.args.is_empty() or not ref.args[0] is int:
		return key
	var specific: String = "%s:%d" % [key, ref.args[0]]
	for table: Dictionary in [step_policy, policy]:
		if table.has(specific):
			return specific
	return key


## 值为数组时按出现次序逐个取用（步骤内计数），用完后沿用最后一个。
func _lookup(key: String, fallback: int) -> int:
	for table: Dictionary in [step_policy, policy]:
		if not table.has(key):
			continue
		var value: Variant = table[key]
		if value is Array:
			var sequence: Array = value
			var used: int = _sequence_used.get(key, 0)
			_sequence_used[key] = used + 1
			var entry: Variant = sequence[mini(used, sequence.size() - 1)]
			var token: String = str(entry)
			if token.begins_with("stock_type:") or token == "stock_best":
				var slot: int = stock_of_type.call(
					token.get_slice(":", 1).to_int() if token != "stock_best" else -1
				)
				return slot
			if token.begins_with("ship_type:") or token == "ship_best":
				# 到问的时候才换成船 uid：要选的可能是本步刚买的船。ship_best 是载重最大的船（型号 -1）。
				var ship: int = ship_of_type.call(
					token.get_slice(":", 1).to_int() if token != "ship_best" else -1
				)
				return ship
			var picked: int = entry
			return picked
		var single: int = value
		return single
	return fallback


## 每个步骤开始时调用：清空序列计数并换上本步覆盖。
func begin_step(overrides: Dictionary) -> void:
	step_policy = overrides
	_sequence_used = {}
	_detail_target = -2


func _has_answer(key: String) -> bool:
	return step_policy.has(key) or policy.has(key)


## 默认作答前的门：航行版遇到没登记的提示键记下并（非收集模式）判为意外输入。
func _default_allowed(key: String) -> bool:
	if (
		not strict_prompts
		or _has_answer(key)
		or key in KNOWN_DEFAULTS
		or key.begins_with(ORIGINAL_CONFIRM_PREFIX)
	):
		return true
	var row: Dictionary = unknown_prompts.get(key, {"count": 0, "entry": current_entry})
	var count: int = row["count"]
	row["count"] = count + 1
	unknown_prompts[key] = row
	if collect_prompts:
		return true
	unexpected.append("unknown_prompt key=%s" % key)
	push_error("ROUTE_UNKNOWN_PROMPT key=%s entry=%s" % [key, current_entry])
	return false


func _record(key: String, value: int) -> void:
	decisions.append({"key": key, "value": value, "entry": current_entry})


func choose(menu: MenuSpec) -> Choice:
	await _guard()
	var key: String = key_of_menu(menu)
	if menu is ShipDetailSpec and (growth == null or not growth.answers_menu(menu)):
		return _ship_detail(menu as ShipDetailSpec, key)
	if growth != null and growth.answers_menu(menu):
		var picked: int = growth.choose(menu)
		_record(key, picked)
		return Choice.cancel() if picked == -1 else Choice.answer(picked)
	if voyage != null and voyage.answers_menu(menu):
		var planned: int = voyage.choose(menu)
		_record(key, planned)
		return Choice.cancel() if planned == -1 else Choice.answer(planned)
	var fallback: int = -1
	for option: MenuOption in menu.options:
		if option.enabled:
			fallback = option.value
			break
	var value: int = _lookup(key, fallback)
	if value == -1:
		_record(key, -1)
		return Choice.cancel()
	var valid: bool = false
	for option: MenuOption in menu.options:
		valid = valid or (option.value == value and option.enabled)
	if not valid:
		unexpected.append("菜单 %s 没有可选的值 %d" % [key, value])
		return Choice.cancel()
	_record(key, value)
	return Choice.answer(value)


## RC-156：单件画面取代二手选单；步骤里仍按原版库存槽写 "shipyard.used"，这里翻到那一条再答“是”。
## 新造（stock_no 0）与没写答案时答当前页“是”；写 -1 则取消。
func _ship_detail(detail: ShipDetailSpec, key: String) -> Choice:
	if detail.stock_no > 0:
		if _detail_target == -2:
			_detail_target = _lookup("shipyard.used", detail.stock_no - 1)
			_detail_turns = 0
		if _detail_target == -1:
			_detail_target = -2
			_record(key, -1)
			return Choice.cancel()
		if detail.stock_no - 1 != _detail_target and _detail_turns < detail.pages:
			_detail_turns += 1
			_record(key, ShipDetailSpec.NEXT)
			return Choice.answer(ShipDetailSpec.NEXT)
		if detail.stock_no - 1 != _detail_target:
			unexpected.append("二手单件画面找不到库存第 %d 条" % (_detail_target + 1))
			_detail_target = -2
			return Choice.cancel()
	_detail_target = -2
	_record(key, ShipDetailSpec.YES)
	return Choice.answer(ShipDetailSpec.YES)


func confirm(question: TextRef) -> Choice:
	await _guard()
	var key: String = _coded(key_of_confirm(question), question)
	if growth != null and growth.answers_confirm(question):
		var accepted: int = growth.confirm(question)
		_record(key, accepted)
		return Choice.answer(accepted)
	if not _default_allowed(key):
		return Choice.cancel()
	var value: int = _lookup(key, 1)
	_record(key, value)
	return Choice.answer(value)


func input_number(prompt: TextRef, min_v: int, max_v: int) -> Choice:
	await _guard()
	var key: String = _coded("input_number:" + String(prompt.id), prompt)
	if growth != null and growth.answers_number(prompt):
		var count: int = clampi(growth.number(prompt, max_v), min_v, max_v)
		_record(key, count)
		return Choice.answer(count)
	if voyage != null and voyage.answers_number(prompt):
		var amount: int = clampi(voyage.number(prompt, max_v), min_v, max_v)
		_record(key, amount)
		return Choice.answer(amount)
	if not _default_allowed(key):
		return Choice.cancel()
	var value: int = clampi(_lookup(key, min_v), min_v, max_v)
	_record(key, value)
	return Choice.answer(value)


## 命名默认取消；步骤或策略用 "input_name:<提示 id>" 给出名字时照填（买船命名取消会重问）。
func input_name(prompt: TextRef, _max_cells: int, _initial: TextRef = null) -> Choice:
	await _guard()
	var key: String = "input_name:" + String(prompt.id)
	if growth != null and growth.answers_name(prompt):
		var given: String = growth.ship_name()
		decisions.append({"key": key, "value": given, "entry": current_entry})
		var answer: Choice = Choice.answer(0)
		answer.text = given
		return answer
	for table: Dictionary in [step_policy, policy]:
		if table.get(key) is String:
			var name: String = table[key]
			decisions.append({"key": key, "value": name, "entry": current_entry})
			var named: Choice = Choice.answer(0)
			named.text = name
			return named
	return Choice.cancel()


func show_text(ref: TextRef) -> Choice:
	await _guard()
	texts += 1
	_note_text(ref)
	return Choice.answer(0)


func append_text(ref: TextRef) -> void:
	await _guard()
	texts += 1
	_note_text(ref)


func wait_continue(page: Array[TextRef]) -> Choice:
	await _guard()
	for ref: TextRef in page:
		_note_text(ref)
	return Choice.answer(0)


func _note_text(ref: TextRef) -> void:
	if ref == null:
		return
	recent_texts.append("%s %s" % [ref.id, JSON.stringify(ref.args)])
	if voyage != null and RouteVoyage.storm_begin(ref):
		voyage.note_storm_begin()
	if recent_texts.size() > RECENT_TEXTS:
		recent_texts.pop_front()


func pick_on_map(spec: MapPickSpec) -> Choice:
	await _guard()
	if voyage != null and voyage.answers_pick(spec):
		var point: int = voyage.pick(spec)
		_record("map:" + String(spec.id), point)
		return Choice.cancel() if point < 0 else Choice.answer(point)
	if tactic == "duel" and directed_pick.is_valid():
		var selected: Choice = directed_pick.call(spec)
		_record("map:" + String(spec.id), -1 if selected.cancelled else selected.value)
		return selected
	# 撤退途中移动后的攻击点选一律放弃；战后俘获点选也放弃，不要敌船。
	if spec.id != &"combat.capture" and not (tactic == "retreat" and spec.id == &"combat.attack"):
		unexpected.append("未预期的地图点选：" + String(spec.id))
	return Choice.cancel()


func city_input() -> CityCommand:
	await _guard()
	unexpected.append("推进器不经城镇行走输入")
	var command: CityCommand = CityCommand.new()
	command.cancelled = true
	return command


func sea_input() -> SeaCommand:
	await _guard()
	if voyage != null:
		return voyage.sea_command()
	unexpected.append("推进器不经海上输入")
	var command: SeaCommand = SeaCommand.new()
	command.cancelled = true
	return command


## 旗舰先由游戏 AI 规则（AiTurnFlow）行动一次，再选“待机”结束本船回合；不经移动/点选输入。
func battle_input(spec: BattleInputSpec) -> BattleCommand:
	await _guard()
	if tactic == "duel" and directed.is_valid():
		var selected: BattleCommand = directed.call(spec)
		_record("battle:" + String(spec.id) + ":" + String(selected.action), selected.value)
		return selected
	if tactic == "retreat" and retreat.is_valid():
		var planned: BattleCommand = retreat.call(spec)
		return planned
	var command: BattleCommand = BattleCommand.new()
	if spec.id != &"combat.command":
		unexpected.append("未预期的海战输入：" + String(spec.id))
		command.cancelled = true
		return command
	if tactic == "autopilot" and autopilot.is_valid():
		await autopilot.call(spec)
	command.action = &"wait"
	return command


## 单挑固定出招：进攻用 2，防守用 0（防守的上一招为 0 时下一次进攻不受前招折减，见 DuelRules.damage）。
## 甲板读招（默认规则，RC-475）：出第一张够得着的牌（同 test_duel_deck_formal_flow），都够不着就上前；终局答继续。
## 暗牌交锋（已退役，只剩显式设置）：扣手里第一张能出的牌，没有就不出；推演总猜攻。
func duel_input(spec: DuelInputSpec) -> DuelCommand:
	await _guard()
	var command: DuelCommand = DuelCommand.new()
	var deck: DeckDuelSpec = spec as DeckDuelSpec
	if deck != null:
		command.action = DeckDuelSpec.PLAY
		command.value = deck.actions.find(DeckDuelSide.FORWARD)
		for index: int in deck.actions.size():
			var row: Dictionary = deck.cards.get(deck.actions[index], {})
			var attack: bool = DeckDuelRules.kind(row) == DeckDuelRules.ATTACK
			if (
				deck.hand.has(deck.actions[index])
				and not (attack and DeckDuelCatalog.number(row, "reach") < deck.distance)
			):
				command.value = index
				break
		command.value = maxi(command.value, 0)
		return command
	var clash: DuelClashSpec = spec as DuelClashSpec
	if clash == null:
		command.value = 2 if spec.id == &"duel.attack" else 0
	elif clash.asking == DuelClashSpec.ASK_PREDICT:
		command.action = DuelClashSpec.PREDICT
	else:
		command.action = DuelClashSpec.PASS
		var first: int = clash.playable.find(true)
		if first >= 0:
			command.action = DuelClashSpec.PLAY
			command.value = first
	return command
