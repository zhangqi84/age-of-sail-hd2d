# 账册清单确认卡（用户 2026-11-04 选方向 A，效果图 local/confirm-card/a_*_1920.png）：带金额的确认、舰船销毁与投资结果。
# 规则层给数据，界面排版；作答走 UiPort.confirm，问句仍是原文，经典皮肤照旧弹原文确认框。
class_name ConfirmCardSpec
extends MenuSpec

const MENU: StringName = &"confirm.card"
const NO: int = 0
const YES: int = 1
## 清单卡上的文字钮（link）被点：作答值 2，只在带 link 的卡上出现（经典皮肤只有是／否，不会答出它）。
const LINK: int = 2
const ACTION: int = 3
## A3 ②b 版式：AUTO 照旧（损失清单、金额卡、结果卡）；QUESTION 纯问句卡；CHECKLIST 清单确认卡（定稿帧 14）。
const LAYOUT_AUTO: int = 0
const LAYOUT_QUESTION: int = 1
const LAYOUT_CHECKLIST: int = 2
## A2 城市对账②：只读委托卡（复用接委托时的羊皮纸委托书，居中，只有“关闭”）。
const LAYOUT_COMMISSION: int = 3
## A3 船-05（定稿帧 23）：子面板区议价卡——船图、船型、要价／现有／付后，三钮“成交（YES）／还价（NO）／算了（取消）”。
const LAYOUT_DEAL: int = 4
## 清单行行首：不带勾叉（后果列）、红叉、绿勾。
const MARK_NONE: int = -1
const MARK_FAIL: int = 0
const MARK_OK: int = 1

## 红字小标题与大标题（销毁框：“准备销毁”、船名）。
var kicker: TextRef
var title_text: Variant
## 清单或金额上方的说明（“将随船损失”“四分仪要”）。
var caption: TextRef
## 损失分项：每项 [图标键, 名称, 数值]。
var items: Array[Array] = []
## 大号金额；负数表示不写。
var amount: int = -1
## 金额下的一行（“现有 50 金块 0 金币”）。
var footnote: TextRef
## A3 金额卡：成交前现金与成交后现金（付钱减、收钱加）；money < 0 表示不是金额卡，两项都不写。
## money_after 可为负（钱不够），界面据此标红，不改作答。
var money: int = -1
var money_after: int = 0
## 按钮左侧的问句（“可以了吗？”）。
var ask: TextRef
## 默认选中“否”（不可逆的操作）。
var default_no: bool = false
## 只有一个“确认”键（结果卡）。
var notice: bool = false
var layout: int = LAYOUT_AUTO
## 纯问句卡左侧圆章：美术 id（国旗、火漆、图标）；badge_person 有值时放此人头像，优先于 badge。
var badge: StringName = &""
var badge_person: Person
## badge 缺图时退用的美术 id（道具：item.id_<id> 缺图退 item.sel_<image_selector>）。
var badge_fallback: StringName = &""
## 清单卡的行：每项 {"mark": MARK_*, "text": TextRef}。
var checks: Array[Dictionary] = []
## “是”禁用、焦点落在“否”（例如不能出航）；作答仍只有 YES / NO。
var yes_blocked: bool = false
## 清单行下方的文字钮（A3 码-03“调配给 ›”）；为空不画。点它作答 LINK，由流程处理后再问一次。
var link: TextRef
## 出航检查卡上的一键补给，与配给链接分别作答。
var action: TextRef
## 委托卡：委托种类号、种类名、内容行 [行头, 行值]（TextRef）与委托方（定不下来时为 null）。
var commission_mode: int = 0
var commission_kind: TextRef
var commission_rows: Array[Array] = []
var commission_client: TextRef
## 议价卡（LAYOUT_DEAL）：船型（船图）、船型下一行小字、木钮“还价”与文字钮“算了”的字。
var deal_ship_type: int = -1
var deal_sub: TextRef
var haggle: TextRef
var dismiss: TextRef
var accept: TextRef


static func make_loss(name: Variant, items_lost: Array[Array]) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = _make()
	spec.kicker = TextRef.ui("confirm.scrap.kicker")
	spec.title_text = name
	spec.caption = TextRef.ui("confirm.scrap.caption") if not items_lost.is_empty() else null
	spec.items = items_lost
	spec.ask = TextRef.ui("confirm.ask")
	spec.default_no = true
	return spec


## income：这笔是收钱（卖船、卖道具），成交后现金为现有加金额；否则为现有减金额。
static func make_price(
	what: TextRef, price: int, cash: int, income: bool = false
) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = _make()
	spec.caption = what
	spec.amount = price
	spec.footnote = TextRef.ui("confirm.funds", [DisplayFormat.purse(cash)])
	spec.money = cash
	spec.money_after = cash + price if income else cash - price
	return spec


static func make_notice(head: TextRef, what: TextRef, value: int, note: TextRef) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = _make()
	spec.title_text = head
	spec.caption = what
	spec.amount = value
	spec.footnote = note
	spec.notice = true
	return spec


## 报价用：caption 为 confirm.<key>，现有资金取自 economy。
static func quote(
	economy: EconomyService, key: String, price: int, args: Array = [], income: bool = false
) -> ConfirmCardSpec:
	return make_price(TextRef.ui("confirm." + key, args), price, economy.get_money(), income)


## A3 ②b 纯问句卡：顶上红蜡封，左侧人物头像（圆框）或物品图标（无框），问句大字，两钮。
## 只留问句和按钮，不写后果说明、不带副行（用户 11-12 定）。默认焦点“是”；不可逆或有损失的操作设
## default_no（与 make_loss 同一口径）。取消（Esc、右键、手柄 B）返回 Choice.cancelled。
static func question(
	question_text: TextRef, badge_id: StringName = &"", person: Person = null
) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = _make()
	spec.layout = LAYOUT_QUESTION
	spec.ask = question_text
	spec.badge = badge_id
	spec.badge_person = person
	return spec


## A3 ②b 清单确认卡（定稿帧 14 出航检查；卖船、国籍、解雇水手的后果列用 MARK_NONE）。
## blocked：“是”禁用，焦点落在“否”。
static func checklist(
	head: TextRef, rows: Array[Dictionary], question_text: TextRef, blocked: bool = false
) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = _make()
	spec.layout = LAYOUT_CHECKLIST
	spec.title_text = head
	spec.checks = rows
	spec.ask = question_text
	spec.yes_blocked = blocked
	spec.default_no = blocked
	return spec


## A3 船-13 购买确认卡（定稿帧 26）：问句作标题，细线下“价格　×× 金币”大字、“付后现金”一行；
## 版式同清单卡（没有勾叉行）。默认焦点“是”。
## caption 是金额行左边的标签（“价格”）。
static func purchase(head: TextRef, caption: TextRef, price: int, cash: int) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = make_price(caption, price, cash)
	spec.layout = LAYOUT_CHECKLIST
	spec.title_text = head
	return spec


## 只读委托卡：情报“当前委托”与点目标条时用；作答只有“关闭”（YES）。
static func commission(
	mode: int, kind: TextRef, rows: Array[Array], client: TextRef
) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = _make()
	spec.layout = LAYOUT_COMMISSION
	spec.notice = true
	spec.commission_mode = mode
	spec.commission_kind = kind
	spec.commission_rows = rows
	spec.commission_client = client
	return spec


## A3 船-05 议价卡：成交作答 YES、还价作答 NO（同原版答否即议价）、算了为取消。credit 为换购旧船折价，
## 付后现金 = 现有 + 折价 − 要价。
static func deal(
	economy: EconomyService, name: TextRef, ship_type: int, sub: TextRef, price: int, credit: int
) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = make_price(
		TextRef.ui("shipyard.deal.asking"), price, economy.get_money()
	)
	spec.money_after += credit
	spec.layout = LAYOUT_DEAL
	spec.title_text = name
	spec.deal_ship_type = ship_type
	spec.deal_sub = sub
	spec.accept = TextRef.ui("shipyard.deal.accept")
	spec.haggle = TextRef.ui("shipyard.deal.haggle")
	spec.dismiss = TextRef.ui("shipyard.deal.dismiss")
	return spec


func accepts_link(answer: Choice) -> bool:
	return (
		not answer.cancelled
		and ((link != null and answer.value == LINK) or (action != null and answer.value == ACTION))
	)


static func check(mark: int, text: TextRef) -> Dictionary:
	return {"mark": mark, "text": text}


static func _make() -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = ConfirmCardSpec.new()
	spec.id = MENU
	return spec
