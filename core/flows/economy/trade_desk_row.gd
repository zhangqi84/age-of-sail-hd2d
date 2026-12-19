# 单货柜台左货单的一行：商品、船上货物或道具，以及成交卡要显示的只读数据。
class_name TradeDeskRow
extends RefCounted

## 商品 id 或道具 id。
var key: int = -1
var name: TextRef
## 大于等于 0 时按商品配图标。
var goods_id: int = -1
var price: int = 0
## 行情 0..100，负数表示这行没有行情（道具）。
var rate: int = -1
var base_price: int = 0
## 船上数量，负数表示这行不是船上货物。
var amount: int = -1
var ship_uid: int = -1
var slot: int = -1
## 船队现有量（买入页）。
var held: int = 0
## 分组抬头（卖出页的船名）与空舱；null 表示不开新组。
var group: TextRef
var group_free: int = 0
## 行尾标签（已持有、佩戴中、不能卖）；good 绿底，warn 红底。
var tag: TextRef
var tag_good: bool = false
var tag_warn: bool = false
var enabled: bool = true
## 不能成交时写在成交卡上的原因。
var reason: TextRef
var can_haggle: bool = true
## 道具类别；说明先查 desc_key 定稿文案，没有再用原版 desc，都没有就不显示。
var category: TextRef
## 仅原版有等级的装备提供品级和同槽对比。未装备时 comparison 写明空槽，current 为空。
var grade: TextRef
var comparison: TextRef
var current: TextRef
var desc_key: String = ""
var desc: TextRef
## 道具实物图：先查 item.id_<key>，再查 item.sel_<image_selector>。
var image_selector: int = -1
