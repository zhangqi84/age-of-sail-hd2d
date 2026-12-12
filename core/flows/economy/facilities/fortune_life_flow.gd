# 中文32410 / 父325D7：确认→扣50→显示→子流程；不足退出设施。
# 确认否不扣；子名单取消/无人/读档不退已付50；原FF映射CANCELLED。
# A3 ④（主导 11-16，DEC-MODERNIZE）：“显示”改为占卜师一句引子＋签文卡（FortuneCard），原句不再逐句念。
class_name FortuneLifeFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	if not await d.fortune_fee():
		return d.result(true, d.leave_after_fee)
	var reading: Dictionary = FortuneReading.life(ctx.services.economy.hero())
	await FortuneCard.present(d, FortuneCard.life(reading))
	return d.result()
