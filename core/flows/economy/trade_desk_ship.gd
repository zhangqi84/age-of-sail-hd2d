# 单货柜台成交卡的一艘船：舱位和货槽，只读。
class_name TradeDeskShip
extends RefCounted

var uid: int = -1
var name: TextRef
var capacity: int = 0
var free: int = 0
## 补给占的舱位。
var supplies: int = 0
## 各货槽：[商品 id, 数量]。
var goods: Array[Array] = []
var slots: int = 0
var enabled: bool = true
