# 中文2F913：资助0/超过600m拒绝；先显示等待，随后付款及清资助。
# 没有金额或确认输入；读档发生在等待处不付款，正常OK返回。
class_name PalaceGoldFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var world: WorldService = ctx.services.world
	var nation: NationState = world.palace_nation(port_id)
	if nation == null:
		return d.result(true)
	var aid: int = nation.gold_aid_thousands
	match blocked(ctx, nation):
		&"none":
			await d.show(461)
			return d.result()
		&"cash_cap":
			await d.show(530)
			return d.result()
	if not await d.show(462, [aid]):
		return d.result()
	# 等待期间再验额度及现金，不将旧菜单写到新状态。
	if (
		nation.gold_aid_thousands == aid
		and IntOps.s32(IntOps.u32(ctx.services.economy.get_money() + aid * 1000)) <= 600000000
	):
		ctx.services.economy.add_money(aid * 1000, &"palace.gold")
		world.consume_palace_gold(nation.id, aid)
		# A3 ⑥ 王-12：领到后出资金援助卡（结果展示，不加确认）。
		await PalaceAidCard.present(
			d, PalaceAidCard.gold(aid * 1000, IntOps.s32(ctx.services.economy.get_money()))
		)
		if d.valid():
			await d.show(463)
	return d.result()


## 领资助的门：&"none" 没有资助（461）、&"cash_cap" 领了会超过现金上限（530）、&"" 可领。
static func blocked(ctx: FlowContext, nation: NationState) -> StringName:
	var aid: int = nation.gold_aid_thousands
	if aid == 0:
		return &"none"
	if IntOps.s32(IntOps.u32(ctx.services.economy.get_money() + aid * 1000)) > 600000000:
		return &"cash_cap"
	return &""
