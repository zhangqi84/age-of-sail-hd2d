# 中文2DE53：首都父mask2禁用，否则只读六国支持及归属；免费无随机。
# 显示取消不写状态；OK回菜单，禁用CANCELLED。
class_name LodgePortInfoFlow
extends RefCounted

## 六国国旗（美术 flag.<国>）；其余写 flag.unknown。
const FLAGS: Array[String] = ["portugal", "spain", "turkey", "england", "italy", "holland"]


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var world: WorldService = ctx.services.world
	if world.palace_nation(port_id) != null or ctx.state.port(port_id) == null:
		return d.result(true)
	# A3 旅-07（分镜 4.2）：原版三行文字挤在对白框里（RC-134）；改为子面板区信息卡，任意键收起。
	await ctx.ui.choose(card(ctx, port_id))
	return d.result()


## 海港支持度卡：标题是港名、旗是所属国；所属国一行；六国各一行（国旗、国名、支持度）；末行说明。
static func card(ctx: FlowContext, port_id: int) -> InfoCardSpec:
	var world: WorldService = ctx.services.world
	var owner: int = world.get_port_owner(port_id)
	var spec: InfoCardSpec = InfoCardSpec.card(port_name(ctx, port_id), flag(owner))
	var owner_name: Variant = CombatText.nation(owner)
	spec.pairs([[TextRef.ui("lodge.support.owner"), owner_name]])
	var rows: Array[Dictionary] = []
	var support: Array = ctx.state.port(port_id).support
	for nation: int in mini(support.size(), FLAGS.size()):
		var amount: int = support[nation]
		rows.append({"icon": flag(nation), "name": CombatText.nation(nation), "value": amount})
	spec.rule().table(rows).lines([TextRef.ui("lodge.support.note")])
	return spec


static func flag(nation: int) -> StringName:
	if nation >= 0 and nation < FLAGS.size():
		return StringName("flag." + FLAGS[nation])
	return &"flag.unknown"


## 港名：改过名的补给港用新名，否则原版港名。
static func port_name(ctx: FlowContext, port_id: int) -> TextRef:
	for location: PortLocation in ctx.state.port_locations:
		if location.id == port_id:
			if not location.custom_name.is_empty():
				return TextRef.ui("name.value", [location.custom_name])
			return TextRef.of(location.name_text_id)
	return TextRef.ui("modern.port_unavailable")
