# #73：中文12619/12627/1268F；仅主角合并大副/航海长，不能全员最大化。
class_name CombatStats
extends RefCounted

var leadership: int = 0
var battle_level: int = 0
var swordplay: int = 0
var own_battle_level: int = 0
var seamanship: int = 0
var nav_level: int = 0
var luck: int = 0
var gunnery: bool = false


static func for_captain(state: GameState, identity: int) -> CombatStats:
	var person: Person = state.person(identity)
	if person == null:
		Diagnostics.warn(&"combat.captain_missing", {"id": identity})
		return null
	var result: CombatStats = CombatStats.new()
	result.own_battle_level = person.battle_level
	result.seamanship = person.seamanship
	result.nav_level = person.nav_level
	result.luck = person.luck
	result._include(person)
	if identity == state.player.hero_id:
		for post: Person.Post in [Person.Post.FIRST_MATE, Person.Post.CHIEF_NAVIGATOR]:
			var officer: Person = RosterRules.officer(state, post)
			if officer != null:
				result._include(officer)
	return result


func _include(person: Person) -> void:
	leadership = maxi(leadership, person.leadership)
	battle_level = maxi(battle_level, person.battle_level)
	swordplay = maxi(swordplay, person.swordplay)
	gunnery = gunnery or "gunnery" in person.skills
