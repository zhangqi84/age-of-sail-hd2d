# 中文1DE58..1DEFB：六主角及60；60迭代的级别指针停在6，属性helper仍取60。
class_name NationGrowth
extends RefCounted


static func run(ctx: FlowContext, rng: GameRng) -> void:
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	if hero == null or ctx.services.fleet == null:
		Diagnostics.warn(&"world.rival_growth_inputs_missing")
		return
	for ordinal: int in [0, 1, 2, 3, 4, 5, 60]:
		var identifier: int = ctx.data.id_of(StringName("original:person:%d" % ordinal))
		if identifier == hero.id:
			continue
		var person: Person = ctx.state.person(identifier)
		var level_person: Person = person
		if ordinal == 60:
			level_person = ctx.state.person(ctx.data.id_of(&"original:person:6"))
		if person == null or level_person == null:
			continue
		for kind: int in 2:
			var field: String = "nav_level" if kind == 0 else "battle_level"
			var old: int = level_person.get(field)
			var target: int = hero.get(field)
			if target <= old:
				continue
			var difference: int = target - old
			var delta: int = difference if kind == 0 else IntOps.div_trunc(difference, 2)
			delta += rng.roll(2, &"world.rival.level") + 1
			# 6210342008批准：这是原schema假设修正，不是DEC-DEFECTS；属性仍封100。
			if ctx.services.fleet.commit_world_person(
				level_person.id, {field: IntOps.u8(old + delta)}
			):
				raise_attributes(ctx, person, kind, delta, rng)


static func raise_attributes(
	ctx: FlowContext, person: Person, kind: int, count: int, rng: GameRng
) -> void:
	var fields: Array[String] = ["leadership"]
	fields.append_array(
		["seamanship", "knowledge", "intuition"] if kind == 0 else ["courage", "swordplay"]
	)
	for index: int in count:
		var patch: Dictionary = {}
		for field: String in fields:
			var old: int = person.get(field)
			patch[field] = mini(
				100, old + rng.roll(3 if field == "leadership" else 5, &"world.rival.attribute")
			)
		ctx.services.fleet.commit_world_person(person.id, patch)
