# 中文324E9 / 父325D7：确认→扣50→显示/子流程，无候选也不退款。
# 确认否不扣；不足退出父设施；读档中断不写新状态，正常OK。
# A3 ④（主导 11-16，DEC-MODERNIZE）：“显示”改为占卜师一句引子＋签文卡（FortuneCard），原句不再逐句念。
class_name FortuneLoveFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	if not await d.fortune_fee():
		return d.result(true, d.leave_after_fee)
	var reading: Dictionary = FortuneReading.love(ctx.state, port_id)
	await FortuneCard.present(d, FortuneCard.love(reading))
	return d.result()
