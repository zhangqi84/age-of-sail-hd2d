# #146 中文21852四行他船、101FE/1023E状态列；只读无随机。
class_name InformationPanelRules
extends RefCounted

const SERIALS: Array[int] = [
	0x3d600, 0x3d605, 0x3d60c, 0x3d613, 0x3d61a, 0x3d621, 0x3d628, 0x3d62f, 0x3d636, 0x3d63d
]


static func status(row: Dictionary) -> Array[TextRef]:
	var result: Array[TextRef] = []
	var flagship: bool = row["flagship"]
	if flagship:
		result.append(InformationText.main(0x46081))
		return result
	var orders: int = row["orders"]
	result.append(
		InformationText.main(0x46026 if orders & 8 else (0x4602c if orders & 4 else 0x46032))
	)
	result.append(InformationText.main(0x46038 if orders & 1 else 0x4603e))
	result.append(InformationText.main(0x46044 if orders & 2 else 0x4604a))
	result.append(InformationText.main(0x46050 if orders & 0x10 else 0x46058))
	if orders & 0x80:
		var target: BattleUnit = row["target"]
		if target != null:
			# BattleInitializer将原己/援标记投影为role高80位；编号来自目标而非本船。
			result.append(InformationText.main(0x46060 if target.role & 0x80 else 0x46063))
			if target.ordinal >= 0 and target.ordinal < SERIALS.size():
				result.append(
					InformationText.main(0x46066, [InformationText.main(SERIALS[target.ordinal])])
				)
			else:
				Diagnostics.warn(&"combat.information_serial_unresearched")
		else:
			Diagnostics.warn(&"combat.information_target_missing")
	else:
		result.append(InformationText.main(0x46069))
	return result


static func enemy_ship(
	state: GameState, data: GameData, unit: BattleUnit, admiral_id: int
) -> Dictionary:
	var ship: Ship = state.ship(unit.ship_uid)
	var admiral: Person = state.person(admiral_id)
	if ship == null or admiral == null or data == null:
		return {"valid": false}
	var kind: ShipTypeDef = data.ship_type(ship.type_id)
	if kind == null:
		return {"valid": false}
	var current: Array[int] = [unit.durability, unit.rudder, unit.sails, unit.crew]
	var maximum: Array[int] = [
		unit.max_durability, kind.base_rudder, kind.base_sails, ship.crew_capacity
	]
	var fields: Array[Dictionary] = []
	fields.append(
		InformationText.row(
			&"fleet", InformationText.message(0x376, [InformationText.person_first(admiral)])
		)
	)
	for index: int in current.size():
		fields.append(
			InformationText.row(
				StringName("stat_%d" % index),
				InformationText.message(
					0x37f,
					[
						InformationText.menu(InformationText.SHIP_LABELS[index]),
						current[index],
						maximum[index]
					]
				)
			)
		)
	return {
		"valid": true,
		"title": InformationText.message(0x374, [InformationText.ship_name(ship)]),
		"fields": fields
	}
