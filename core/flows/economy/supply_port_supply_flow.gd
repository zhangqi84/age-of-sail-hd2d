# 补给港COMMAND01：不刷新普通港行情引用；零指针继承值由HarborRules显式保留。
class_name SupplyPortSupplyFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	return await HarborSupplyFlow.run(ctx, port_id, true)
