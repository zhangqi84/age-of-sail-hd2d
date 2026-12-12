# 需求：REQ-M07-SUMMARY、REQ-M07-PEOPLE、REQ-M07-SHIPS   验收：ACC-M07-SUMMARY、ACC-M07-PEOPLE、ACC-X-WIDTH
extends GutTest


## ACC-M07-PEOPLE-C13
func test_information_people_include_unassigned_roster_and_preserve_order() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.party.person_ids.fill(-1)
	state.party.person_ids[2] = 7
	state.party.person_ids[4] = 9
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var before: Dictionary = state.to_dict()
	var rows: Array = service.list_information_people()
	assert_eq(rows, [0, 7, 9])
	assert_eq(state.to_dict(), before)


## ACC-M07-SUMMARY-C22
## ACC-M07-SUMMARY-C11
func test_ship_info_uses_verified_load_and_does_not_refresh_cache() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var inventory: ShipInventory = state.inventories[0]
	inventory.water = 19
	inventory.food = 29
	inventory.materials = 3
	inventory.ammunition = 4
	inventory.load_cache = 999
	inventory.cargo_goods_ids.fill(-1)
	inventory.cargo_amounts.fill(0)
	inventory.cargo_goods_ids[0] = 0
	inventory.cargo_amounts[0] = 7
	state.player_fleet().ships[0].crew = 12
	state.player_fleet().ships[0].cannons = 5
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var before: Dictionary = state.to_dict()
	var info: Dictionary = service.get_ship_info(2000)
	var valid: bool = info.get("valid", false)
	var stats: Dictionary = info["stats"]
	var supplies: int = stats["supplies"]
	var load_value: int = stats["load"]
	var water: int = stats["water"]
	var food: int = stats["food"]
	assert_true(valid)
	assert_eq(supplies, 17)
	assert_eq(load_value, 34)
	assert_eq(water, 1)
	assert_eq(food, 2)
	assert_eq(state.to_dict(), before)


## ACC-M07-PEOPLE-C14
## ACC-M07-SUMMARY-C11
func test_person_info_keeps_source_width_and_excludes_luck_row() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.person(0).age = 255
	state.person(0).nav_exp = 65535
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var before: Dictionary = state.to_dict()
	var info: Dictionary = service.get_person_info(0, true)
	var valid: bool = info.get("valid", false)
	var stats: Dictionary = info["stats"]
	var age: int = stats["age"]
	var experience: int = stats["nav_exp"]
	var abilities: Array = stats["abilities"]
	assert_true(valid)
	assert_eq(age, 255)
	assert_eq(experience, 65535)
	assert_eq(abilities.size(), 7)
	var fields: Array = info["fields"]
	for field: Dictionary in fields:
		if field["key"] == &"nav_exp":
			var ref: TextRef = field["value"]
			assert_eq(ref.args, [-1], "原WORD 65535经%d显示为有符号-1，查询本值不写回")
	assert_eq(state.to_dict(), before)


## ACC-M07-SUMMARY-C23、ACC-M07-SUMMARY-C28
func test_empty_cargo_does_not_show_stale_amounts() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.inventories[0].cargo_goods_ids.fill(-1)
	state.inventories[0].cargo_amounts.fill(65535)
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	Diagnostics.clear()
	var info: Dictionary = service.get_cargo_info(2000)
	var fields: Array = info["fields"]
	assert_eq(fields.size(), 0)
	assert_eq(state.inventories[0].cargo_amounts[0], 65535)
	assert_eq(Diagnostics.history().size(), 0, "空槽哨兵必须在查数据前跳过，不应产生错误诊断")
	state.inventories[0].cargo_goods_ids[0] = 9999
	service.get_cargo_info(2000)
	var issues: Array[Dictionary] = Diagnostics.history()
	var missing: bool = false
	for issue: Dictionary in issues:
		var detail: Dictionary = issue["data"]
		if (
			issue["code"] == &"data.id_missing"
			and detail.get("table") == "goods"
			and detail.get("id") == 9999
		):
			missing = true
	assert_true(missing, "非空无效货物仍须保留原诊断，不能吞错误")


## ACC-M07-SUMMARY-C24
func test_lord_money_and_relations_are_derived_without_mutation() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.player.money = 123456
	var fame: HeroFame = HeroFame.new()
	fame.id = state.player.hero_id
	fame.trade = 65535
	fame.relations = [0, 100, 255]
	state.hero_fame = [fame]
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var before: Dictionary = state.to_dict()
	var info: Dictionary = service.get_lord_info()
	var fields: Array = info["fields"]
	# RC-006：持有金钱一行“12 金块 3,456 金币”，金块在前。
	var purse: TextRef = fields[0]["value"]
	var key: StringName = fields[0]["key"]
	assert_eq(key, &"money")
	assert_eq(purse.id, &"ui:money.purse")
	assert_eq(purse.args, [12, 3456])
	# RC-138：中文 CE66..CEBF 国名与数值同一行（labeled），冒号后紧接 |关系-100|。
	var contributions: Array = []
	var inks: Array = []
	for field: Dictionary in fields:
		var row_key: StringName = field["key"]
		assert_ne(row_key, &"contribution", "数值不再单独占一行")
		if row_key == &"nation":
			var label: TextRef = field["label"]
			assert_eq(label.id, &"dos-zh:MESSAGE.DAT:byte:00006711")
			var ref: TextRef = field["value"]
			contributions.append([ref.id, ref.args])
			inks.append(field.get("ink", -1))
	# RC-139 / DEC-MODERNIZE（11-16 改按规则分档）：<80“敌对 n”、80～100“中立 n”、>100“友好 n”，n 为友好度本身。
	assert_eq(
		contributions,
		[
			[&"ui:info.relation_hostile", [0]],
			[&"ui:info.relation_neutral_value", [100]],
			[&"ui:info.relation_friendly", [255]]
		]
	)
	# RC-139：“敌对”用原版色号 2（0x394 = ESC C2），中立、友好照常色（11-16 颜色跟词走）。
	assert_eq(inks, [2, -1, -1])
	assert_eq(state.to_dict(), before)


## ACC-M07-SUMMARY-C25
func test_enemy_fleet_summary_uses_default_shares_without_inventory() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var enemy: Fleet = Fleet.from_dict(state.player_fleet().to_dict())
	enemy.uid = 9000
	enemy.admiral_id = 1
	enemy.ships[0].crew = 100
	enemy.ships[0].durability = 50
	enemy.ships[0].cannons = 0
	state.fleets.append(enemy)
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var wind: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/navigation/wind.json")
	)
	assert_true(data._load_navigation(wind))
	var kind: Dictionary = data.rows_for_test(&"ship_types")[0]
	kind.merge({"min_crew": 10, "capacity": 100, "wind_matrix_column": 0}, true)
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var before: Dictionary = state.to_dict()
	var info: Dictionary = service.get_fleet_info(enemy.uid)
	var valid: bool = info["valid"]
	assert_true(valid)
	if not valid:
		return
	var fields: Array = info["fields"]
	var numbers: TextRef = fields[5]["value"]
	# crew100*(100-50-25)/100=25；2*耐久50+25=125。
	assert_eq(numbers.args, [50, 125])
	assert_eq(state.to_dict(), before)


## ACC-M07-SUMMARY-C29：单一survey向量，非年龄BYTE测试。
## ACC-M07-PEOPLE-C34
func test_skill_highlight_uses_source_bit_order() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.person(0).skills = ["survey"]
	var service: FleetService = FleetService.new(state, null, EventBus.new())
	var info: Dictionary = service.get_person_info(0)
	var fields: Array = info["fields"]
	var enabled: Array[bool] = []
	for field: Dictionary in fields:
		if field["key"] == &"skill":
			var active: bool = field["active"]
			enabled.append(active)
	assert_eq(enabled, [true, false, false, false, false])


## ACC-M07-SUMMARY-C30
func test_rank_table_uses_original_person_key_after_id_remapping() -> void:
	# 通过公开内容包装载真实扩展key，不修改GameData内部表或原版稳定键。
	var data: GameData = GameData.load_from(PackFixture.write_package(), ["ext_demo"])
	assert_not_null(data)
	for identifier: int in [5, 1000]:
		var state: GameState = GameState.from_dict(data.initial_state())
		state.player.hero_id = identifier
		var fame: HeroFame = HeroFame.new()
		fame.id = identifier
		fame.rank = 1
		state.hero_fame = [fame]
		var key: String = data.key_of(&"persons", identifier)
		assert_eq(key, "original:person:5" if identifier == 5 else "ext_demo:person:sample")
		var service: FleetService = FleetService.new(state, data, EventBus.new())
		var info: Dictionary = service.get_person_info(state.player.hero_id)
		var fields: Array = info["fields"]
		var found: bool = false
		for field: Dictionary in fields:
			if field["key"] == &"rank":
				found = true
				var row: TextRef = field["value"]
				var rank: TextRef = row.args[0]
				assert_eq(
					rank.id,
					(
						&"dos-zh:MAIN.EXE:byte:0003DBDD"
						if key == "original:person:5"
						else &"dos-zh:MAIN.EXE:byte:0003DB83"
					)
				)
		assert_true(found)


## ACC-M07-SUMMARY-C31
func test_service_panel_projection_preserves_fields_and_rejects_invalid_info() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var service: FleetService = FleetService.new(state, null, EventBus.new())
	assert_null(service.build_information_panel(&"test.invalid", {"valid": false}))
	var info: Dictionary = service.get_person_info(state.player.hero_id)
	var before: Dictionary = state.to_dict()
	var panel: InfoPanelSpec = service.build_information_panel(&"test.person", info)
	assert_not_null(panel)
	assert_eq(panel.id, &"test.person")
	var fields: Array = info["fields"]
	assert_eq(panel.fields, fields)
	assert_eq(state.to_dict(), before)


## FLEET-5：中文21AAC..21B0E 关联船：最后一艘此人指挥的活动船，否则最后一艘主角指挥的活动船。
func test_linked_ship_prefers_own_command_then_last_hero_ship() -> void:
	var raw: Dictionary = SyntheticData.state_dict()
	var player: Dictionary = raw["player"]
	var hero: int = player["hero_id"]
	var meta: Dictionary = raw["meta"]
	meta["next_uid"] = 6000
	var ships: Array = raw["ships"]
	var inventories: Array = raw["inventories"]
	var fleets: Array = raw["fleets"]
	var fleet: Dictionary = fleets[0]
	var members: Array = fleet["ships"]
	var ship_template: Dictionary = ships[0]
	var inventory_template: Dictionary = inventories[0]
	var member_template: Dictionary = members[0]
	# 槽序：2000 主角、2001 人物7、2002 主角；2003 人物7但不活动。
	for row: Array in [[2001, 7, 1], [2002, hero, 1], [2003, 7, 2]]:
		var uid: int = row[0]
		var ship: Dictionary = ship_template.duplicate(true)
		ship["uid"] = uid
		ship["slot"] = ships.size()
		ships.append(ship)
		var inventory: Dictionary = inventory_template.duplicate(true)
		inventory["uid"] = uid + 1000
		inventory["slot"] = inventories.size()
		inventory["ship_uid"] = uid
		inventory["captain_id"] = row[1]
		inventories.append(inventory)
		var member: Dictionary = member_template.duplicate(true)
		member["uid"] = uid + 2000
		member["slot"] = members.size()
		member["ship_uid"] = uid
		member["activity"] = row[2]
		members.append(member)
	var state: GameState = GameState.from_dict(raw)
	assert_not_null(state)
	if state == null:
		return
	assert_eq(InformationProjection.linked_ship(state, 7), 2001)
	assert_eq(InformationProjection.linked_ship(state, hero), 2002)
	assert_eq(InformationProjection.linked_ship(state, 9), 2002, "无人指挥时取最后一艘主角船")
	state.player_fleet().ships[1].activity = 2
	assert_eq(InformationProjection.linked_ship(state, 7), 2002, "不活动的船不算")


## FLEET-5：己方人物情报在岗位前显示关联船名（39D）；敌方面板不显示。
func test_person_info_shows_linked_ship_before_post() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var keys: Array[StringName] = []
	var ship_row: TextRef = null
	for field: Dictionary in service.get_person_info(state.player.hero_id, true)["fields"]:
		keys.append(field["key"])
		if field["key"] == &"ship":
			ship_row = field["value"]
	assert_eq(keys.find(&"ship") + 1, keys.find(&"post"))
	assert_not_null(ship_row)
	if ship_row != null:
		assert_eq(ship_row.id, InformationText.message(0x39d).id)
	var enemy: Array[StringName] = []
	for field: Dictionary in service.get_person_info(state.player.hero_id, false)["fields"]:
		enemy.append(field["key"])
	assert_false(enemy.has(&"ship"))


## FLEET-6：中文21632 头部“%s级”（船型模板船名）在船名前；216CC 分工标签 379 在人数 37A 前。
func test_ship_info_shows_type_header_and_crew_role_label() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var keys: Array[StringName] = []
	var refs: Dictionary = {}
	var labels: Dictionary = {}
	for field: Dictionary in service.get_ship_info(2000)["fields"]:
		var key: StringName = field["key"]
		keys.append(key)
		refs[key] = field["value"]
		labels[key] = field["label"]
	var kind: ShipTypeDef = data.ship_type(state.ship(2000).type_id)
	if kind.template_name_text_id.is_empty():
		assert_false(keys.has(&"type"))
	else:
		assert_eq(keys.slice(0, 2), [&"type", &"name"])
		var header: TextRef = refs[&"type"]
		assert_eq(header.id, InformationText.main(0x47abb).id)
	assert_false(keys.has(&"crew_roles_label"))
	var label: TextRef = labels[&"crew_roles"]
	assert_eq(label.id, InformationText.message(0x379).id)


## RC-082：补给四值带“水/粮食/资材/弹药”标签，积载率标签与百分比同一行，翻页不再分开。
func test_ship_info_values_carry_labels() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var supply_labels: Array[StringName] = []
	var keys: Array[StringName] = []
	for field: Dictionary in service.get_ship_info(2000)["fields"]:
		keys.append(field["key"])
		var caption: TextRef = field["label"]
		if field["key"] == &"supply":
			assert_not_null(caption)
			if caption != null:
				supply_labels.append(caption.id)
		if field["key"] == &"load_percent":
			assert_not_null(caption)
			if caption != null:
				assert_eq(caption.id, InformationText.message(0x37c).id)
	var expected: Array[StringName] = []
	for offset: int in InformationText.SUPPLY_LABELS:
		expected.append(InformationText.main(offset).id)
	assert_eq(supply_labels, expected)
	assert_false(keys.has(&"load_label"))
