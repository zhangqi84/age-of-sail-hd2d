# MOD08:DOS:EXPLORE:RULE:locate：首个原版80..89；R2/R2先于785与严格>20000资金门。
class_name TreasureMapFlow
extends RefCounted


static func first_map(ctx: FlowContext) -> ItemState:
	var originals: PackedInt32Array = ctx.data.pool(&"items", &"original")
	for identifier: int in ctx.state.party.item_ids:
		if not originals.has(identifier):
			continue
		var key: String = ctx.data.key_of(&"items", identifier)
		var ordinal: int = key.get_slice(":", 2).to_int()
		if ordinal < 80 or ordinal > 89:
			continue
		for item: ItemState in ctx.state.items:
			if item.id == identifier:
				return item
	return null


static func run(ctx: FlowContext, world: WorldService) -> FlowResult:
	var item: ItemState = first_map(ctx)
	if item == null:
		return FlowResult.make()
	var site: DiscoveryDef = ctx.data.discovery(item.rating_or_discovery)
	if site == null or ctx.services.economy == null:
		world.warn_once(&"world.treasure_map_target_missing")
		return FlowResult.make()
	var coordinates: Dictionary = ExploreRules.locate(
		Vector2i(site.world_x, site.world_y), ctx.rng.main
	)
	var dialog: WorldDialog = WorldDialog.new(ctx, world)
	var fee: ConfirmCardSpec = ConfirmCardSpec.quote(ctx.services.economy, "treasure_map", 20000)
	if not await dialog.confirm(785, [], fee):
		return dialog.result()
	# 中文32D6D..32EAE：现金按signed32比较，须严格大于20000。
	if IntOps.s32(ctx.services.economy.get_money()) <= 20000:
		await dialog.show(239)
		return dialog.result()
	ctx.services.economy.add_money(-20000, &"world.treasure_map")
	# 中文32E6A..32EA3：786等键；783、纬度、经度、784接成一框再等键。
	if not await dialog.show(786):
		return dialog.result()
	await dialog.show(783, WorldText.locate_args(coordinates))
	return dialog.result()
