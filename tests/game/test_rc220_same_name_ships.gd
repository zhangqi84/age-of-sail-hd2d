# 验收：无（RC-220：舰队里同名船在逐船列表带舰队序号，不改船名、不改选项值）
extends GutTest

var data: GameData
var state: GameState
var text: TextService


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())
	state = GameState.from_dict(data.initial_state())
	text = TextService.load_from("res://content/text")
	var fleet: Fleet = state.player_fleet()
	fleet.ships.clear()
	for index: int in 3:
		if index >= state.ships.size():
			var copy: Ship = Ship.from_dict(state.ships[0].to_dict())
			copy.uid = state.ships[0].uid + index
			state.ships.append(copy)
		var ship: Ship = state.ships[index]
		ship.custom_name = ""
		ship.name_text_id = "ui:common.yes" if index == 0 else "ui:common.no"
		var desc: FleetShip = FleetShip.new()
		desc.ship_link = "ship"
		desc.ship_uid = ship.uid
		desc.activity = 1
		desc.slot = index
		fleet.ships.append(desc)


func _shown(id: String, ship: Ship) -> String:
	var ref: TextRef = PresentationRefs.resolve(TextRef.ui(id, [ship.uid]), state, data)
	var plain: String = text.format(ref).text.replace(String.chr(0x2060), "")
	return plain.replace(String.chr(0xA0), " ")


func test_same_default_names_carry_fleet_order() -> void:
	var name: String = text.format(TextRef.ui("common.no")).text
	var unique: String = text.format(TextRef.ui("common.yes")).text
	assert_eq(_shown("fleet.ship", state.ships[0]), unique, "不同名不加序号")
	assert_eq(_shown("fleet.ship", state.ships[1]), name + " 2号")
	assert_eq(_shown("ship.name", state.ships[2]), name + " 3号")
	assert_eq(_shown("world.ship", state.ships[2]), name + " 3号")
	assert_eq(_shown("combat.ship", state.ships[1]), name + " 2号")


func test_harbor_cell_rows_differ() -> void:
	var rows: Array[String] = []
	for index: int in [1, 2]:
		var cell: TextRef = TextRef.ui("harbor.cell", [state.ships[index].uid, "water"])
		rows.append(text.format(PresentationRefs.resolve(cell, state, data)).text)
	assert_ne(rows[0], rows[1], "码头补给两组行能分清")


func test_custom_names_compare_by_text() -> void:
	state.ships[1].custom_name = "海鸥"
	assert_eq(_shown("fleet.ship", state.ships[1]), "海鸥", "改名后不再同名")
	state.ships[2].custom_name = "海鸥"
	assert_eq(_shown("fleet.ship", state.ships[2]), "海鸥 3号")


func test_ships_outside_fleet_stay_plain() -> void:
	state.player_fleet().ships[2].activity = 0
	var name: String = text.format(TextRef.ui("common.no")).text
	assert_eq(_shown("fleet.ship", state.ships[1]), name, "另一艘不在舰队里，不算同名")
	assert_eq(_shown("fleet.ship", state.ships[2]), name)
