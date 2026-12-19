# ST5只投影/原生边界；12模式主体保留在SNR0，由EventRunner执行。
class_name TaskRules
extends RefCounted

# 中文2B446讨债逃跑港域；31EB8线索族（31EFE..31F06的R42与后续79+R41）。
# 原版抽样域不吸纳扩展港口/人物；只替换字面量，不改变抽取次数与顺序。
const ORIGINAL_LOW_PORT_COUNT: int = 42
const ORIGINAL_HIGH_PORT_COUNT: int = 58
const ORIGINAL_TASK_PERSON_FIRST: int = 79
const ORIGINAL_TASK_PERSON_COUNT: int = 41
## 讨债的银行港（原版 13 号港，public-task-targets.md §2）。
const DEBT_PORT: int = 13
## 最高爵位（公爵）：MAIN 爵位名表 3DB7A 共 10 条（0..9）。
const MAX_RANK: int = 9


static func offers(state: GameState, port: int) -> Array[TaskOffer]:
	var result: Array[TaskOffer] = []
	if state == null or state.story.public_phase & 255 != 0:
		return result
	var bank: StoryVars = StoryVars.new(state.story, "public")
	if bank.flag("flag_16") and bank.flag("flag_17"):
		return result
	for row: int in 3:
		var value: Variant = bank.read("v%d" % row)
		var seed_value: Variant = bank.read("v%d" % (row + 3))
		if not value is int or not seed_value is int:
			Diagnostics.warn(&"story.task_candidate_not_numeric")
			return []
		var numeric: int = value
		var snapshot: int = seed_value
		var type: int = IntOps.u8(numeric)
		if type > 4:
			Diagnostics.warn(&"story.task_candidate_outside_original_domain")
			return []
		var offer: TaskOffer = TaskOffer.new()
		offer.row = row
		offer.mode = type + 1
		offer.seed_snapshot = snapshot
		offer.port_id = port
		result.append(offer)
	# RC-116：同种类出现不止一次时按出现顺序编号（1 起），只出现一次的为 0。
	for offer: TaskOffer in result:
		var same: Array[TaskOffer] = result.filter(
			func(other: TaskOffer) -> bool: return other.mode == offer.mode
		)
		if same.size() > 1:
			offer.duplicate_index = same.find(offer) + 1
	return result


## 中文2B048..2B061（请客）与2DB31..2DB64（码头）的共同门：公共章字节D5E为0，
## D62低两位（B16|B17）非零且bit2（B18）为0。码头另比港口国籍，见RoyalInvitationFlow。
static func invitation_armable(state: GameState) -> bool:
	if state == null or state.story.public_phase & 255 != 0:
		return false
	var bank: StoryVars = StoryVars.new(state.story, "public")
	return (bank.flag("flag_16") or bank.flag("flag_17")) and not bank.flag("flag_18")


## CH2B524..2B528：独立本金通道，不能复用E6的600M封顶。
static func debt_amount(units: int) -> int:
	return IntOps.s16(units) * 50000


static func number(bank: StoryVars, slot: int) -> int:
	var value: Variant = bank.read("v%d" % slot)
	if value is int:
		return value
	Diagnostics.warn(&"story.task_slot_not_numeric", {"slot": slot})
	return 0


## 当前公共委托的只读投影（B1，读法照 docs/research/public-task-targets.md 第 4 节）。
## 给原版号，不换算名称：mode、section 总有；以下各键只在该种委托有数据时出现。
## - port：目的港原版号（mode 1、3 读 v17，2、4 读 v16，5 固定 13）；home：目的地是母港王宫（6、9–12）；
## - nation：国家（7、8 的目的国、12 的敌国，v18）；goods、quantity：商品与数量（1、2、6）；
## - pirates：剩余海盗（4，v19）；allies：目标同盟港数（9）；points：目标珍宝点数（10）；
## - person：欠债人（5 进行中）或线索水手（11），active：讨债已接手；clue_port、treasure：秘宝线索港与宝物（11）；
## - days：剩余天数（1–5，1、2、5 在第 0 节读不到不给），负数为逾期。
## 原版号 255 表示未定，不给。只读，不写任务变量。
static func current(state: GameState) -> Dictionary:
	var result: Dictionary = {"mode": 0, "section": 0}
	if state == null:
		return result
	var phase: int = state.story.public_phase
	var mode: int = phase & 255
	var section: int = (phase >> 8) & 255
	result["mode"] = mode
	result["section"] = section
	if mode == 0:
		return result
	var bank: StoryVars = StoryVars.new(state.story, "public")
	var v16: int = IntOps.u8(number(bank, 16))
	var v17: int = IntOps.u8(number(bank, 17))
	var v18: int = number(bank, 18)
	var v19: int = number(bank, 19)
	match mode:
		1, 3:
			_put(result, "port", v17)
		2, 4:
			_put(result, "port", v16)
		5:
			result["port"] = DEBT_PORT
		6, 9, 10, 11, 12:
			result["home"] = true
		7, 8:
			_put(result, "nation", v18)
	if mode == 1:
		_put(result, "pickup", v16)
	if mode in [1, 2, 6]:
		_put(result, "goods", IntOps.u8(v18))
		result["quantity"] = v19
	match mode:
		1:
			result["delivered"] = section >= 1 and bank.flag("flag_0")
		3:
			_put(result, "origin", v16)
			result["delivered"] = bank.flag("flag_1") or bank.flag("flag_2")
		7, 8:
			result["delivered"] = bank.flag("flag_1")
		4:
			result["pirates"] = v19
		5:
			_put(result, "person", v17)
			result["active"] = v18 != 0
		9:
			result["allies"] = v19
		10:
			result["points"] = v19
		11:
			_put(result, "clue_port", v16)
			_put(result, "person", v17)
			result["treasure"] = v18
		12:
			result["delivered"] = bank.flag("flag_2")
			_put(result, "nation", v18)
	if mode >= 1 and mode <= 5 and not (mode in [1, 2, 5] and section == 0):
		var clock: Calendar = state.calendar
		var today: int = (clock.year_offset * 12 + clock.month) * 30 + clock.day
		result["days"] = number(bank, 24) - today
	return result


static func _put(result: Dictionary, key: String, value: int) -> void:
	if value >= 0 and value != 255:
		result[key] = value
