# FACILITY:08:COMMAND:01：预检→金额→提交；取消不改现金和余额编码。
# 已确认整笔提交后返回OK；输入取消返回CANCELLED，父层承担时间。
class_name BankWithdrawFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	return await BankFlow.run(ctx, BankRules.WITHDRAW)
