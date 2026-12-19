# MOD08 C03：港→地点，首次发现或首次远处抽签失败均结束；不把传闻40改成发现20。
class_name LookoutFlow
extends RefCounted


static func run(ctx: FlowContext, world: WorldService, view: Rect2i, radius: int) -> FlowResult:
	if ctx.state.world.current_port_id != -1 or ctx.state.player_fleet() == null:
		return FlowResult.make()
	var intuition: int = 0
	var people: Array[int] = [ctx.state.player.hero_id]
	people.append_array(ctx.state.party.person_ids)
	for identifier: int in people:
		var person: Person = ctx.state.person(identifier)
		if person != null:
			intuition = maxi(intuition, person.intuition)
	var player: Fleet = ctx.state.player_fleet()
	var pos: Vector2i = Vector2i(player.world_x, player.world_y)
	var bounds := LookoutRules.bounds(pos, radius)
	# RC-180：原版池每步只取一次（逐个港口、发现物现算，海上每步要多花几十毫秒）。
	var ports := ctx.data.world_ids_in(&"ports", bounds)
	var original_ports := PackedInt32Array()
	if not ports.is_empty():
		original_ports = ctx.data.pool(&"ports", &"original")
	for identifier: int in ports:
		var location: PortLocation = find_port(ctx.state, identifier)
		if location == null or location.known or location.lookout_excluded:
			continue
		var definition: PortDef = ctx.data.port(identifier)
		var found: int = LookoutRules.detect(
			pos,
			Vector2i(definition.world_x, definition.world_y),
			view,
			radius,
			ctx.state.voyage.anomaly == 3,
			intuition,
			rng_for(ctx, original_ports, identifier)
		)
		if found < 0:
			return FlowResult.make()
		if found == 1:
			# #321 中文36321..36331：先写日志type9（港口），再置已知位。
			world.append_voyage_log(VoyageLogRules.KIND_PORT_FOUND, identifier)
			location.known = true
			ctx.events.emit(&"world.port_discovered", {"id": identifier, "log_type": 9})
			var economic: PortState = ctx.state.port(identifier)
			return await notice(
				ctx, world, identifier, true, 50 if economic == null else 25 * economic.geography_id
			)
	var sites := ctx.data.world_ids_in(&"discoveries", bounds)
	var original_sites := PackedInt32Array()
	if not sites.is_empty():
		original_sites = ctx.data.pool(&"discoveries", &"original")
	for identifier: int in sites:
		var site: DiscoveryState = world.discovery(identifier)
		if site == null or site.excluded or site.rumor:
			continue
		var definition: DiscoveryDef = ctx.data.discovery(identifier)
		var found: int = LookoutRules.detect(
			pos,
			Vector2i(definition.world_x, definition.world_y),
			view,
			radius,
			ctx.state.voyage.anomaly == 3,
			intuition,
			rng_for(ctx, original_sites, identifier)
		)
		if found < 0:
			return FlowResult.make()
		if found == 1:
			site.rumor = true
			return await notice(ctx, world, identifier, false, 50)
	return FlowResult.make()


## original：该表的原版池（GameData.pool(表, &"original")），原版实体取主随机流，扩展实体取扩展流。
static func rng_for(ctx: FlowContext, original: PackedInt32Array, identifier: int) -> GameRng:
	return ctx.rng.main if original.has(identifier) else ctx.rng.ext


static func find_port(state: GameState, identifier: int) -> PortLocation:
	for location: PortLocation in state.port_locations:
		if location.id == identifier:
			return location
	return null


static func notice(
	ctx: FlowContext, world: WorldService, identifier: int, port: bool, fame: int
) -> FlowResult:
	var dialog: WorldDialog = WorldDialog.new(ctx, world)
	ctx.events.emit(&"world.lookout_notice", {"id": identifier, "port": port})
	if fame != 0:
		world.add_fame(&"adventure", fame, &"world.lookout")
		await dialog.show(476, [fame])
	return dialog.result()
