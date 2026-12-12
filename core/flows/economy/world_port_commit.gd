# #84/83 中文390DC/39237及月度港口结算：K08拥有写回，调用方负责顺序与截断。
class_name WorldPortCommit
extends RefCounted

const FIELDS: Array[String] = [
	"commerce",
	"commerce_investment",
	"industry",
	"industry_investment",
	"support",
	"market_rates",
	"order_days"
]


static func apply(state: GameState, port_id: int, values: Dictionary) -> bool:
	var row: PortState = state.port(port_id)
	if row == null or values.is_empty():
		return _reject()
	for key: Variant in values:
		if not FIELDS.has(key):
			return _reject()
	var merged: Dictionary = row.to_dict()
	merged.merge(values.duplicate(true), true)
	var checked: PortState = PortState.from_dict(merged)
	if checked == null:
		return _reject()
	# 整个单次patch先校验；不同业务步骤仍分别提交，不回滚先前步骤。
	for key: String in values:
		row.set(key, checked.get(key))
	return true


static func _reject() -> bool:
	Diagnostics.warn(&"economy.world_port_patch_rejected")
	return false
