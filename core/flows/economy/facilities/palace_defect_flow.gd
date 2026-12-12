# 中文2F7F6：一次确认；否只提示不提交，是逐步写国籍/目的港/援助/关系。
# 原否返回映射CANCELLED；提交后无取消点，不重置爵位/赠船次数。
class_name PalaceDefectFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var world: WorldService = ctx.services.world
	var nation: NationState = world.palace_nation(port_id)
	if nation == null:
		return d.result(true)
	var name: TextRef = TextRef.of(StringName(ctx.services.economy.hero().last_name_text_id))
	# 契约 29（portrait-callsites.md 2F805）：7E60 国王窗说 458 起，函数内不关窗，由王宫父流程关。
	var location: PortLocation = NationDomain.location(ctx.state, port_id)
	ctx.ui.show_portrait(
		DialogPortrait.Kind.KING, location.nation_id & 7 if location != null else -1
	)
	# A3 ⑥ 王-11：纯问句确认卡（用户 11-12：确认卡不写后果说明），不可逆，焦点默认“否”。
	var accepted: bool = await d.confirm(458, [name], card(ctx))
	if not d.valid():
		DialogPortrait.close(ctx)
		return d.result()
	if not accepted:
		if d.valid():
			await d.show(459)
		DialogPortrait.close(ctx)
		return d.result(true)
	var told: bool = await d.show(460)
	DialogPortrait.close(ctx)
	if not told:
		return d.result()
	if not world.palace_defect(port_id):
		return d.result(true)
	return d.result()


## 申请国籍确认卡：只有国王的问句与是／否，焦点默认“否”（改投他国不可撤回）。
static func card(ctx: FlowContext) -> ConfirmCardSpec:
	var hero: Person = ctx.services.economy.hero()
	var spec: ConfirmCardSpec = ConfirmCardSpec.question(
		FacilityText.message(458, [TextRef.of(StringName(hero.last_name_text_id))])
	)
	spec.default_no = true
	return spec
