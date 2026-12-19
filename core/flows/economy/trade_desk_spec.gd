# 单货柜台（用户 2026-11-05 选买卖方向 B，效果图 local/trade-ui/b_*）：左货单、中成交卡，一屏走完选货、选船、定量、成交。
# 规则层给数据，界面排版；选中行、船和数量由界面写回，作答值是下面的动作，取消即离开。
class_name TradeDeskSpec
extends MenuSpec

const MENU: StringName = &"trade.desk"
const DEAL: int = 1
const HAGGLE: int = 2
const ALL: int = 3
const SWITCH: int = 4
const EQUIP: int = 5
## 行情 50 是常价；比常价按 rate - 50。
const NORMAL_RATE: int = 50

## market_buy、market_sell、shop_buy、shop_sell。
var mode: StringName
## trade 或 haggle（成交卡下半换成讲价）。
var stage: StringName = &"trade"
var rows: Array[TradeDeskRow] = []
var ships: Array[TradeDeskShip] = []
var money: int = 0
## 货单底部说明。
var note: Array[TextRef] = []
## 背包已用与总格数（道具店）。
var bag_used: int = 0
var bag_size: int = 0
## 店员这句话：讲价时写在气泡，成交页写在说明行。
var say: TextRef
## 讲价的开价和出价。
var asked: int = 0
var offer: int = 0
## 讲成的价：商品或道具 id → 单价。成交后由流程清掉。
var agreed: Dictionary[int, int] = {}
## 界面写回。
var selected: int = 0
var ship: int = -1
## 负数表示取默认量。
var quantity: int = -1
## 刚成交返回本页：若仍选中原货且余额不足下一箱，首帧暂不以红字拒购压过成交卡（UX-004）；
## 玩家再次选货、切船或发指令后清零。
var just_dealt: bool = false


static func start(desk_mode: StringName) -> TradeDeskSpec:
	var spec: TradeDeskSpec = TradeDeskSpec.new()
	spec.id = MENU
	spec.mode = desk_mode
	return spec


func buying() -> bool:
	return mode in [&"market_buy", &"shop_buy"]


func market() -> bool:
	return mode in [&"market_buy", &"market_sell"]


func row() -> TradeDeskRow:
	return rows[selected] if selected >= 0 and selected < rows.size() else null


func find_ship(uid: int) -> TradeDeskShip:
	for candidate: TradeDeskShip in ships:
		if candidate.uid == uid:
			return candidate
	return null


## 重建货单后按 key 找回选中行，找不到就夹在范围内。
func reselect(key: int, ship_uid: int = -1) -> void:
	for index: int in rows.size():
		if rows[index].key == key and (ship_uid < 0 or rows[index].ship_uid == ship_uid):
			selected = index
			return
	selected = clampi(selected, 0, maxi(0, rows.size() - 1))
