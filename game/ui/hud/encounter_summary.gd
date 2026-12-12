# 验收：无（A2 海上 10、11、12 定稿帧：遭遇卡取数；只读状态，不改状态、不取随机）
# 遭遇卡内容：提督、国旗与国名、舰队类别、活动船的船型。国籍口径与侦察情报窗一致
# （SeaScoutFlow.kind_args）：disguised 时海盗显示伪装国；来袭时（disguised=false）按真实国籍，海盗挂海盗旗。
class_name EncounterSummary
extends RefCounted

## 国家序号 → 国旗切图键（flag.*，N2）；序号外用 unknown。
const FLAGS: Array[String] = [
	"portugal", "spain", "turkey", "england", "italy", "holland", "pirate"
]
const PIRATE: int = 6
## 卡上最多列几艘船（同侦察窗 SeaScoutFlow.SHIP_SLOTS）。
const SHIPS: int = 10


## 返回 {uid, person_id, name, nation, kind, flag, pirate, ships: [{type_id, name}]}；舰队或提督不在时为空。
static func of(ctx: FlowContext, fleet_uid: int, disguised: bool, label: Callable) -> Dictionary:
	var state: GameState = ctx.state
	var fleet: Fleet = state.fleet(fleet_uid)
	var person: Person = state.person(fleet.admiral_id) if fleet != null else null
	if person == null:
		return {}
	var nation: int = person.nation_id
	if disguised:
		nation = SeaScoutRules.shown_nation(ctx.data, person)
	var pirate: bool = nation == PIRATE
	var kind: String = ""
	if not pirate:
		var kind_ref: TextRef = InformationText.menu(
			SeaScoutFlow.KINDS[SeaScoutRules.fleet_kind(person)]
		)
		kind = label.call(kind_ref)
	var nation_ref: Variant = CombatText.nation(nation)
	var nation_text: String = label.call(nation_ref) if nation_ref is TextRef else ""
	var ships: Array[Dictionary] = []
	for desc: FleetShip in fleet.ships.slice(0, SHIPS):
		var ship: Ship = state.ship(desc.ship_uid) if desc.activity == 1 else null
		var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id) if ship != null else null
		if definition == null:
			continue
		var type_name: String = label.call(TextRef.of(StringName(definition.name_text_id)))
		ships.append({"type_id": ship.type_id, "name": type_name})
	var name: String = label.call(InformationText.person_name(person))
	return {
		"uid": fleet_uid,
		"person_id": person.id,
		"name": name,
		"nation": nation_text,
		"kind": kind,
		"flag": FLAGS[nation] if nation >= 0 and nation < FLAGS.size() else "unknown",
		"pirate": pirate,
		"ships": ships,
	}
