# 补给港COMMAND00与普通码头共用出港门、提交与取消；不重复扣食水。
class_name SupplyPortSailFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	return await HarborSailFlow.run(ctx, port_id)
