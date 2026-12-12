# SUPPLY-HARBOR COMMAND02 / EN2E411：926→输入→全港重名→927/928。
# 取消value1交给父层退出；重名和成功value0返回菜单，旧名在提交前一直保留。
class_name SupplyPortRenameFlow
extends RefCounted
# #121批准改为8格；仅英文EN2E411，中文地址仍待绑定。
const NAME_CELLS: int = 8


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var dialog: HarborDialog = HarborDialog.new(ctx)
	if not await dialog.show(926):
		return dialog.result()
	var choice: Choice = await ctx.ui.input_name(TextRef.ui("harbor.name"), NAME_CELLS)
	if not dialog.valid():
		return dialog.result()
	if choice.cancelled:
		return FlowResult.make(FlowResult.Kind.OK, 1)
	if choice.text.is_empty() or choice.text.length() > NAME_CELLS:
		Diagnostics.warn(&"harbor.invalid_name_cells")
		return dialog.result()
	for location: PortLocation in ctx.state.port_locations:
		if location.id == port_id:
			continue
		var other: String = location.custom_name
		if other.is_empty():
			other = ctx.data.original_name(location.name_text_id)
		if other.is_empty():
			# TODO(needs-research): 新内容包原名未绑定K04，不能把缺失名称当作不重名。
			Diagnostics.warn(&"harbor.port_name_unavailable", {"port_id": location.id})
			return dialog.result()
		if other == choice.text:
			await dialog.show(927)
			return dialog.result()
	if not ctx.services.world is WorldService:
		Diagnostics.warn(&"harbor.rename_world_unwired")
		return dialog.result()
	var world: WorldService = ctx.services.world
	if world.rename_supply_port(port_id, choice.text):
		await dialog.show(928, [choice.text])
	return dialog.result()
