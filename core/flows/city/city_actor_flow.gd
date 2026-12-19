# CT-3：只在城市临时状态内接入人物，原版DD3B/DE82，主流程G由K13负责。
class_name CityActorFlow
extends RefCounted


static func initialize(ctx: FlowContext, walk: CityWalkState) -> void:
	walk.daylight = CityActorRules.daylight(ctx.state.calendar.tick)
	var location: PortLocation = NationDomain.location(ctx.state, walk.port_id)
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	var special: bool = false
	if location != null and hero != null:
		var nation: NationState = NationDomain.nation(ctx.state, location.nation_id)
		if nation != null:
			special = CityActorRules.hostile_at_harbor(
				walk.map,
				walk.position(),
				ctx.state.calendar.tick,
				location.nation_id,
				hero.nation_id,
				nation.blockaded
			)
	walk.actors = CityActorRules.initial_actors(walk.map, special)
	CityActorRules.clear_door_zones(walk.map, walk.actors, walk.position())
	walk.night_actors_settled = not walk.daylight
	walk.prompt_counter = 10
	# TODO(needs-research): 原03EA应用G/首入城随机前缀K由K13生产；不猜测随机预热。
	# 原0533/0534导入字段映射存在研究差异，不扩大本批去改Calendar存档布局。
	Diagnostics.warn(&"city.native_entry_prefix_unverified")
