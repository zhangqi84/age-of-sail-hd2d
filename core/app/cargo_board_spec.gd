# A3 舰-07 积载分配工作台（定稿帧 19）：上排选船卡、下面搬运表，每行 ‹ › 直接搬，页脚“全部装上”。
# 规则层照旧给选船名单（ShipyardUi 的名单＋船况卡，option.value 为船 uid），另带只读的积载表 board
# （ShipCargoAllocateFlow.board 的字典，每行多带暂存数 pending）。经典皮肤或没有接管的界面照旧画名单、
# 答船 uid，流程照原来的“选船→选货→数量框”三层走。接管的界面用下面三个静态函数造作答（存在 Choice.text，
# 与 PickListSpec.action_of 同法），流程每答一次就写回、重算 board、再问一次。
class_name CargoBoardSpec
extends PickListSpec

enum Command { NONE, TAB, SET, LOAD_ALL }

const _TAB: String = "cargo.tab:"
const _SET: String = "cargo.set:"
const _ALL: String = "cargo.all"

## ShipCargoAllocateFlow.board 的字典：{pool:[{kind,goods_id,amount}],
## ships:[{uid, rows:[{kind,goods_id,amount,limit,pending}], used, capacity}]}；
## rows 与选船后的货物菜单同序，limit -1 为满 9 项不能放。
var board: Dictionary = {}
## 当前选中的船（ships 下标）。
var ship: int = 0
## 当前船各行的货名，与 board.ships[ship].rows 同序。
var item_names: Array[TextRef] = []
## 各船名，与 board.ships 同序。
var ship_names: Array[TextRef] = []
## 顶栏“港名－来源”的来源名（人事进为“人事”、造船厂交付进为“造船厂”）；空时顶栏不改。
var section: TextRef


## 切到第 index 条船（ships 下标）。
static func tab(index: int) -> Choice:
	var choice: Choice = Choice.answer()
	choice.text = _TAB + str(index)
	return choice


## 当前船第 row 行装到 amount（这艘船上该货调整后的总量，与数量框同口径；超出 0..limit 由流程夹回）。
static func set_amount(row: int, amount: int) -> Choice:
	var choice: Choice = Choice.answer()
	choice.text = "%s%d,%d" % [_SET, row, amount]
	return choice


## 全部装上：暂存货物按当前船行序装进当前船，装不下的留在暂存。
static func load_all() -> Choice:
	var choice: Choice = Choice.answer()
	choice.text = _ALL
	return choice


## 这次作答是哪种工作台命令；名单作答（船 uid）、取消为 NONE。
static func command(choice: Choice) -> Command:
	if choice == null or choice.cancelled:
		return Command.NONE
	if choice.text.begins_with(_TAB):
		return Command.TAB
	if choice.text.begins_with(_SET):
		return Command.SET
	if choice.text == _ALL:
		return Command.LOAD_ALL
	return Command.NONE


## 命令带的整数：TAB 为 [船下标]，SET 为 [行, 总量]；其他为空。格式不对返回空。
static func numbers(choice: Choice) -> Array[int]:
	var out: Array[int] = []
	var body: String = ""
	match command(choice):
		Command.TAB:
			body = choice.text.substr(_TAB.length())
		Command.SET:
			body = choice.text.substr(_SET.length())
		_:
			return out
	for part: String in body.split(","):
		if not part.is_valid_int():
			return [] as Array[int]
		out.append(part.to_int())
	return out


## 当前船的 uid；没有船为 -1。
func ship_uid() -> int:
	var ships: Array = board.get("ships", [])
	if ship < 0 or ship >= ships.size():
		return -1
	var entry: Dictionary = ships[ship]
	var uid: int = entry.get("uid", -1)
	return uid
