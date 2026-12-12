# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:port-economy
class_name PortState
extends RefCounted

## 现代身份/派生；写入者 K08
var id: int = 0
## port-economy:00；写入者 K08
var commerce: int = 0
## port-economy:02；写入者 K08
var commerce_investment: int = 0
## port-economy:04；写入者 K08
var industry: int = 0
## port-economy:06；写入者 K08
var industry_investment: int = 0
## port-economy:08；写入者 K08
var support: Array[int] = []
## port-economy:0E；写入者 K08
var market_rates: Array[int] = []
## port-economy:18；写入者 K08
var specialty_price: int = 0
## port-economy:1A；写入者 K08
var specialty_goods_id: int = 0
## port-economy:1B；写入者 K08
var specialty_threshold_tens: int = 0
## port-economy:1C；写入者 K08
var geography_id: int = 0
## port-economy:1D；写入者 K08
var shop_item_ids: Array[int] = []
## port-economy:20；写入者 K08
var secret_item_id: int = 0
## port-economy:21；写入者 K08
var trade_region_id: int = 0
## port-economy:22；写入者 K08
var ship_stock_selector: int = 0
## port-economy:23；写入者 K08
var order_days: int = 0
## port-economy:24；写入者 K08
var drink_selector: int = 0


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["commerce"] = commerce
	result["commerce_investment"] = commerce_investment
	result["industry"] = industry
	result["industry_investment"] = industry_investment
	result["support"] = support.duplicate()
	result["market_rates"] = market_rates.duplicate()
	result["specialty_price"] = specialty_price
	result["specialty_goods_id"] = specialty_goods_id
	result["specialty_threshold_tens"] = specialty_threshold_tens
	result["geography_id"] = geography_id
	result["shop_item_ids"] = shop_item_ids.duplicate()
	result["secret_item_id"] = secret_item_id
	result["trade_region_id"] = trade_region_id
	result["ship_stock_selector"] = ship_stock_selector
	result["order_days"] = order_days
	result["drink_selector"] = drink_selector
	return result


static func from_dict(data: Dictionary) -> PortState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["PortState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: PortState = PortState.new()
	result.id = data["id"]
	result.commerce = data["commerce"]
	result.commerce_investment = data["commerce_investment"]
	result.industry = data["industry"]
	result.industry_investment = data["industry_investment"]
	var support_values: Array = data["support"]
	result.support.assign(support_values)
	var market_rates_values: Array = data["market_rates"]
	result.market_rates.assign(market_rates_values)
	result.specialty_price = data["specialty_price"]
	result.specialty_goods_id = data["specialty_goods_id"]
	result.specialty_threshold_tens = data["specialty_threshold_tens"]
	result.geography_id = data["geography_id"]
	var shop_item_ids_values: Array = data["shop_item_ids"]
	result.shop_item_ids.assign(shop_item_ids_values)
	result.secret_item_id = data["secret_item_id"]
	result.trade_region_id = data["trade_region_id"]
	result.ship_stock_selector = data["ship_stock_selector"]
	result.order_days = data["order_days"]
	result.drink_selector = data["drink_selector"]
	return result
