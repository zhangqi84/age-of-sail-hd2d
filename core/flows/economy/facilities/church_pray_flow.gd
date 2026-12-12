# 中文31C8A：资格→首次R2/提交幸运及会话位→显示；重复只显示。
# 无业务取消点/费用；读档中断保留旧档已提交，不改新状态；OK回菜单。
class_name ChurchPrayFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var session: FacilitySession = ctx.services.economy.facility_session(&"church", port_id)
	var mode: int = await d.church(port_id)
	if mode < 0 or not d.valid():
		return d.result(true, true)
	if not session.prayed:
		var hero: Person = ctx.services.economy.hero()
		var luck: int = mini(100, hero.luck + ctx.rng.main.roll(2, &"church.pray"))
		ctx.services.fleet.apply_world_person(hero.id, {"luck": luck})
		session.prayed = true
	await d.show_church(92 + mode * 712)
	return d.result()
