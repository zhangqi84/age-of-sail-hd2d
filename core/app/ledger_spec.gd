# 情报、行情与登陆分货：左列为已开放的选项，右列只传本阶段允许查看的数据。
# 左右选项值沿用原菜单，详情仍是各自的只读面板，不把面板停留时间计作菜单选择。
class_name LedgerSpec
extends MenuSpec

const GOODS: StringName = &"fleet.information.goods"
const DISCOVERIES: StringName = &"fleet.information.discoveries"
const MARKET: StringName = &"market.rate"
const SHIPS: StringName = &"world.cargo.ship"
const ITEMS: StringName = &"world.cargo.item"


## 价格与分货的共用行：行情为卖价、买价，货物为船上、待分配。负卖价表示当地不卖。
class Line:
	var label: TextRef
	var icon_kind: StringName
	var goods_id: int
	var first: int
	var second: int

	func _init(text: TextRef, kind: StringName, identifier: int, left: int, right: int) -> void:
		label = text
		icon_kind = kind
		goods_id = identifier
		first = left
		second = right


## 积载一览的独立名称与数量，按商品 ID 查，不拆解原文。
var goods_names: Dictionary[int, TextRef] = {}
var quantities: Dictionary[int, int] = {}
## 行情只在确认类别之后带上本页的表和行情说明。
var quotes: Array[Line] = []
var statement: TextRef
## 分货：船名、船型与各船当下的货单。选货阶段沿用左列，只操作右列。
var ships: Array[MenuOption] = []
var ship_types: Dictionary[int, int] = {}
var manifests: Dictionary[int, Array] = {}
var selected_ship: int = -1


func _init(key: StringName, entries: Array[MenuOption]) -> void:
	id = key
	title = TextRef.ui("menu." + String(key))
	options = entries.duplicate()


## 详情的确认仍交给原面板，名单作为只读背景，避免丢失当前行。
func attach(panel: MenuSpec, value: int) -> void:
	panel.context["ledger"] = self
	panel.context["ledger_value"] = value
