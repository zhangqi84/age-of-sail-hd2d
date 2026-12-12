# MOD08 generic-regeneration：中文1D7CE..1D972；姓名两次抽取，重复连同unused比较。
class_name NationPersonnel
extends RefCounted

const ATTRIBUTES: Array[String] = [
	"leadership", "seamanship", "knowledge", "intuition", "courage", "swordplay", "charm", "luck"
]
const SKILLS: Array[String] = ["negotiation", "accounting", "gunnery", "cartography"]


static func regenerate(
	ctx: FlowContext, identifier: int, nation: int, personality: int, rng: GameRng
) -> bool:
	var person: Person = ctx.state.person(identifier)
	if ctx.services.fleet == null or person == null or not names_ready(ctx.data, nation):
		Diagnostics.warn(&"world.regeneration_inputs_missing")
		return false
	var names: Array[String] = choose_names(ctx, identifier, nation, rng)
	var patch: Dictionary = {
		"first_name_text_id": names[0],
		"last_name_text_id": names[1],
		"custom_name": "",
		"age": rng.roll(16, &"world.person.age") + 20
	}
	for field: String in ATTRIBUTES:
		patch[field] = rng.roll(35, &"world.person.attribute") + 60
	patch.nav_level = next_level(person.nav_level, rng)
	patch.battle_level = next_level(person.battle_level, rng)
	patch.nav_exp = 0
	patch.battle_exp = 0
	var flags: int = rng.roll(16, &"world.person.personality") * 16 + personality
	patch.affinity_group = flags & 3
	patch.rival_gift_eligible = bool(flags & 4)
	patch.alternate_speech = bool(flags & 8)
	patch.pub_visible = bool(flags & 16)
	patch.pursuit_roll_variant = bool(flags & 32)
	patch.treat_bonus = bool(flags & 64)
	patch.guard_roll_variant = bool(flags & 128)
	var skill_bits: int = rng.roll(16, &"world.person.skills")
	var skills: Array[String] = []
	for index: int in SKILLS.size():
		if skill_bits & (1 << index):
			skills.append(SKILLS[index])
	patch.skills = skills
	patch.nation_id = nation
	patch.national_command_modifier = false
	patch.fleet_interaction_eligible = true
	patch.stationary_unemployed = false
	patch.wage_arrears = false
	patch.portrait_selector = rng.roll(0x3fff, &"world.person.portrait") | 0xc000
	return ctx.services.fleet.commit_world_person(identifier, patch)


static func names_ready(data: GameData, nation: int) -> bool:
	for index: int in 16:
		for last: bool in [false, true]:
			var key: String = data.name_part(nation, index, last)
			if key.is_empty() or data.original_name(key).is_empty():
				return false
	return true


static func choose_names(
	ctx: FlowContext, identifier: int, nation: int, rng: GameRng
) -> Array[String]:
	while true:
		var first: String = ctx.data.name_part(nation, rng.roll(16, &"world.person.first"), false)
		var last: String = ctx.data.name_part(nation, rng.roll(16, &"world.person.last"), true)
		var duplicate: bool = false
		for other: Person in ctx.state.persons:
			if (
				other.id == identifier
				or (
					String(ctx.data.key_of(&"persons", other.id)).begins_with("original:person:")
					== false
				)
			):
				continue
			if (
				ctx.data.original_name(other.first_name_text_id) == ctx.data.original_name(first)
				and ctx.data.original_name(other.last_name_text_id) == ctx.data.original_name(last)
			):
				duplicate = true
				break
		if not duplicate:
			return [first, last]
	return []


static func next_level(old: int, rng: GameRng) -> int:
	var minimum: int = rng.roll(5, &"world.person.level_minimum") + 8
	var increment: int = rng.roll(4, &"world.person.level_increment") + 2
	return mini(100, maxi(minimum, old + increment))


## 中文1DD0E..1DDCD：未使用先R3门，再R3性格、R6国籍，最后R42港口。
static func monthly(ctx: FlowContext, rng: GameRng) -> void:
	if ctx.services.fleet == null:
		Diagnostics.warn(&"world.personnel_writer_missing")
		return
	for person: Person in NationDomain.persons(ctx.state, ctx.data, NationDomain.FIRST_GENERIC):
		if not person.fleet_interaction_eligible:
			# 缺NAME不能消费一条注定无法完成的初始化链。
			var ready: bool = true
			for nation: int in NationDomain.KINGDOMS:
				ready = ready and names_ready(ctx.data, nation)
			if not ready:
				if ctx.services.world is WorldService:
					(ctx.services.world as WorldService).warn_once(
						&"world.regeneration_inputs_missing"
					)
				else:
					Diagnostics.warn(&"world.regeneration_inputs_missing")
				continue
			if rng.roll(3, &"world.person.activate") != 0:
				continue
			var personality: int = rng.roll(3, &"world.person.initial_personality")
			var nation: int = rng.roll(6, &"world.person.nation")
			if regenerate(ctx, person.id, nation, personality, rng):
				var port: int = ctx.data.id_of(
					StringName("original:port:%d" % rng.roll(42, &"world.person.port"))
				)
				ctx.services.fleet.commit_world_person(
					person.id,
					{"fleet_link": "none", "fleet_uid": -1, "raw_fleet_index": 255, "port_id": port}
				)
		elif (
			person.fleet_link == Person.FleetLink.NONE
			and person.port_id != -1
			and not person.stationary_unemployed
		):
			var ordinal: int = NationDomain.ordinal(ctx.data, person.port_id)
			if ordinal < 0:
				continue
			if rng.roll(3, &"world.person.move_gate") == 0:
				var moved: int = clampi(ordinal + rng.roll(5, &"world.person.move") - 2, 0, 96)
				var port: int = ctx.data.id_of(StringName("original:port:%d" % moved))
				ctx.services.fleet.commit_world_person(person.id, {"port_id": port})
