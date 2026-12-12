# RC-156：造船厂买船、造船的单件画面（ui-hd2d.md §6.6.1，用户 2026-10-31 选 C 版加属性区 S1）。
# 一次下发当前一项（新造按可造船型、二手按库存条）的全部显示数据；作答走 UiPort.choose：
# 是 YES、否 NO，翻页回 PREV / NEXT 由规则层算出新一页再问一次，取消照常。
# 数值都是整数，界面负责千分位、金块拆分与“当前 / 最大”等写法，不在这里拼字。
class_name ShipDetailSpec
extends MenuSpec

const MENU: StringName = &"shipyard.ship_detail"
const NO: int = 0
const YES: int = 1
const PREV: int = 2
const NEXT: int = 3

## 船型 ID：界面取船图 original:ship_type:<id>:card，缺图画空卡。
var ship_type: int = -1
## 0 为新造（副标题“新造”）；N ≥ 1 为二手库存第 N 条。
var stock_no: int = 0
var durability: int = 0
var durability_max: int = 0
var crew_min: int = 0
var crew_max: int = 0
var cargo: int = 0
var cannons: int = 0
## 金币；新造为材料 0 时的报价（DEC-SHIPYARD-PRICE-FIRST）。
var price: int = 0
## RC-410：船型没有防暴风保护（暴风雨伤害 ×5，ShipTypeDef.template_navigation_condition_64 为假）。
var storm_prone: bool = false
## 二手页：本港新造同型船要等的天数（RC-219）；本港造不了或新造页为 -1。
var build_days: int = -1
## 当前页，从 1 起；pages 为可造船型数或库存条数。
var page: int = 1
var pages: int = 1
## 老板念的船型介绍（MESSAGE.DAT）与原版确认问句。
var intro: TextRef
var question: TextRef


## name 同时作菜单标题（经典皮肤退回通用菜单时显示船名）。只有一页时翻页项灰掉。
static func make_detail(name: TextRef, current: int, total: int) -> ShipDetailSpec:
	var spec: ShipDetailSpec = ShipDetailSpec.new()
	spec.id = MENU
	spec.title = name
	spec.page = current
	spec.pages = total
	var paged: bool = total > 1
	spec.options = [
		MenuOption.make(YES, TextRef.ui("common.yes")),
		MenuOption.make(NO, TextRef.ui("common.no")),
		MenuOption.make(PREV, TextRef.ui("shipyard.detail_prev"), paged),
		MenuOption.make(NEXT, TextRef.ui("shipyard.detail_next"), paged),
	]
	return spec
