# RC-262 战利品清单（用户 2026-11-10 选 A2 整张清单，原型 local/loot-ui-mockups/A2）：
# 战果总览、俘获、分货、结果收进同一张羊皮纸。规则层给数据，界面排版；
# 选中的货、船、敌船和数量由界面写回，作答值是下面的动作，取消等于按“完成”。
class_name LootDeskSpec
extends MenuSpec

const MENU: StringName = &"combat.loot.desk"
## 总览：开始分配。结果：继续航行。
const NEXT: int = 1
## 俘获 target 指的敌船。
const CAPTURE: int = 2
## 把 selected 那种货装到 ship 上 quantity 个（负数表示卸回货池）。
const LOAD: int = 3
## 完成俘获或完成分配（随后按阶段问放弃或丢弃）。
const FINISH: int = 4
## 回答清单上的问句（ask 不为空时）。取消按“否”算。
const YES: int = 5
const NO: int = 6

## summary、capture、cargo、result。
var stage: StringName = &"summary"
## 已入账的金币。
var money: int = 0
var prize: TextRef
## 结果页：实际入编后需要补派水手、补任岗位的船。
var capture_notes: Array[TextRef] = []
## 战利品货池：剩余数量。
var rows: Array[LootDeskRow] = []
## 我方船队。
var ships: Array[LootDeskShip] = []
## 可俘获的敌船（俘获阶段），按原顺序。
var targets: Array[LootDeskTarget] = []
## 还能俘获几艘（空闲船位与可派船长取小）。
var capture_left: int = 0
## 我方空闲船位、可派船长（总览）。
var free_slots: int = 0
var free_captains: int = 0
## 结果页：俘获的船名、各船装上的货（[船 uid, 货名 TextRef, 数量]）、丢弃的货。
var captured: Array[TextRef] = []
var loaded: Array[Array] = []
var discarded: Array[LootDeskRow] = []
## 结束俘获或分货时的问句（原逐层流程的 capture_done、cargo_left、cargo_done）；
## 不为空时界面在压暗的清单上弹出小卡，并列出将放弃的敌船（targets）或将丢弃的货（rows 里余量非 0 的）。
var ask: TextRef
## 界面写回。
var selected: int = 0
var ship: int = -1
var target: int = -1
var quantity: int = 0


static func start() -> LootDeskSpec:
	var spec: LootDeskSpec = LootDeskSpec.new()
	spec.id = MENU
	spec.title = TextRef.ui("combat.loot.title")
	return spec


func row() -> LootDeskRow:
	return rows[selected] if selected >= 0 and selected < rows.size() else null


func find_ship(uid: int) -> LootDeskShip:
	for candidate: LootDeskShip in ships:
		if candidate.uid == uid:
			return candidate
	return null


## 未分配总数（底栏）。
func unassigned() -> int:
	var total: int = 0
	for line: LootDeskRow in rows:
		total += line.amount
	return total
