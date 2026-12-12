# 返回映射：数字取消仅当前船无写；列表退出/确认余池→OK并保留此前分配，无整体事务或退款。
# MOD06 pub.dismiss：每次减少立即提交；取消数字无局部写，退出保留，无退款。
class_name PubDismissCrewFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	await PubCrewDistributionFlow.run(ctx, 0, true)
	return FlowResult.make()
