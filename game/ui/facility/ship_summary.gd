# 选船菜单旁船只信息面板的内容（§6.6）：船名、耐久，修理时加修理费。只读当前状态，不涉及规则。
# 从 GameUiCoordinator 移出（协调器控制在 1000 行内）。
class_name ShipSummary
extends RefCounted


static func of(ui: GameUi, ctx: FlowContext, uid: int, menu_id: StringName) -> Dictionary:
	if ctx == null:
		return {}
	var desc: FleetShip = ctx.services.fleet.descriptor(uid)
	var ship: Ship = ctx.state.ship(uid)
	if desc == null or ship == null:
		return {}
	var rows: Array = []
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	if menu_id == &"shipyard.repair.ship" and definition != null:
		var cost: int = ShipyardRules.repair_cost(desc, definition)
		if cost > 0:
			var separator: String = ui.label(TextRef.ui("facility.status.money_separator"))
			(
				rows
				. append(
					[
						ui.label(TextRef.ui("shipyard.info.repair_cost")),
						FacilityView.money_caption(cost, separator),
						"status.gold",
					]
				)
			)
	return {
		"name": ui.label(TextRef.ui("fleet.ship", [uid])),
		# 原版“耐久”字样（MAIN.EXE 48C32）。
		"durability_label": ui.label(TextRef.of(&"dos-zh:MAIN.EXE:byte:00048C32")),
		"type_id": ship.type_id,
		"durability": desc.durability,
		"max_durability": desc.max_durability,
		"rows": rows,
		# A2 城市 09 港内选船预览卡：船型名与炮门数。
		"type":
		ui.label(TextRef.of(StringName(definition.name_text_id))) if definition != null else "",
		"cannons": desc.cannons,
	}
