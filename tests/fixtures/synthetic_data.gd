# M1-A：纯人工合成内容包；不包含原版数值或文本。
class_name SyntheticData
extends RefCounted

static var _serial: int = 0


static func record(model: String) -> Dictionary:
	var spec: Dictionary = ContentSpecs.DEFINITIONS[model]
	var result: Dictionary = _sample(spec)
	if model == "FleetShip":
		result["ship_uid"] = 2000
	return result


static func state_dict() -> Dictionary:
	var data: Dictionary = _sample(ContentSpecs.INITIAL)
	# 通用 Schema 不限制扩展数量；原版测试夹具仍显式生成原版规模。
	var original_counts: Dictionary = {
		"persons": 120, "ports": 100, "port_locations": 130, "items": 100, "discoveries": 100
	}
	for key: String in original_counts:
		var values: Array = []
		for index: int in original_counts[key]:
			var model: String = StateReferenceSpecs.COLLECTIONS[key]
			values.append(record(model))
		data[key] = values
	for key: String in StateReferenceSpecs.COLLECTIONS:
		var rows: Array = data[key]
		for index: int in rows.size():
			var row: Dictionary = rows[index]
			row["id"] = index
	var person: Dictionary = record("Person")
	person.merge({"id": 0, "fleet_link": "fleet", "fleet_uid": 1000}, true)
	data["persons"][0] = person
	var ship: Dictionary = record("Ship")
	ship.merge({"slot": 0, "uid": 2000, "type_id": 0, "cargo_capacity": 100}, true)
	data["ships"] = [ship]
	var inventory: Dictionary = record("ShipInventory")
	inventory.merge({"slot": 0, "uid": 3000, "ship_uid": 2000, "captain_id": 0}, true)
	# 合成夹具的水粮为零，货舱为空。
	for key: String in ["water", "food", "materials", "ammunition", "load_cache"]:
		inventory[key] = 0
	data["inventories"] = [inventory]
	# 库存槽残留健康度：合成值 0（不用原版模板值），保持既有夹具的建船结果。
	var residue: Array = []
	residue.resize(ShipRules.ACTIVE_CAPACITY + ShipRules.RESERVE_CAPACITY)
	residue.fill(0)
	data["inventory_slot_health"] = residue
	var fleet: Dictionary = record("Fleet")
	fleet.merge({"slot": 0, "uid": 1000, "admiral_id": 0}, true)
	var fleet_ship: Dictionary = record("FleetShip")
	fleet_ship.merge({"slot": 0, "uid": 4000, "ship_uid": 2000, "activity": 1}, true)
	fleet["ships"] = [fleet_ship]
	data["fleets"] = [fleet]
	var port: Dictionary = record("PortState")
	port.merge(
		{
			"id": 0,
			"commerce": 500,
			"trade_region_id": 0,
			"market_rates": [50, 50, 50, 50, 50, 50, 50, 50, 50, 50]
		},
		true
	)
	data["ports"][0] = port
	var location: Dictionary = record("PortLocation")
	location["id"] = 0
	data["port_locations"][0] = location
	var meta: Dictionary = data["meta"]
	meta.merge({"data_version": "synthetic", "next_uid": 4001}, true)
	var player: Dictionary = data["player"]
	player["money"] = 10000
	return data


## RC-435：真实存档里只有玩家船有 ShipInventory，NPC 舰队的船没有。从玩家舰队复制出来的 NPC 舰队
## 原先共用玩家船 2000（带 ShipInventory、船长 0），掩盖了近窗航速按 ShipInventory 取船长、真实 NPC 恒为 0
## 的缺陷。这里给 NPC 舰队换一条同样船型、没有 ShipInventory 的船，与真实存档形态一致。
static func npc_ships(state: GameState, fleet: Fleet) -> void:
	var source: Ship = state.ship(2000)
	if source == null:
		return
	var ship: Ship = Ship.from_dict(source.to_dict())
	ship.uid = state.alloc_uid()
	ship.slot = state.ships.size()
	state.ships.append(ship)
	for desc: FleetShip in fleet.ships:
		desc.ship_uid = ship.uid


static func write_package() -> String:
	_serial += 1
	var directory: String = "user://m1_a_synthetic_%d" % _serial
	DirAccess.make_dir_recursive_absolute(directory.path_join("tables"))
	var documents: Dictionary = {"initial_state.json": state_dict()}
	for table_name: String in GameData.TABLES:
		var model: String = GameData.TABLES[table_name]
		var entry: Dictionary = record(model)
		entry["id"] = 0
		if table_name == "trade_regions":
			entry["sell_prices"] = []
			var prices: Array[Dictionary] = []
			for goods_id: int in 46:
				prices.append({"goods_id": goods_id, "price": 100})
			entry["sell_prices"] = prices
			entry["buy_prices"] = [100, 0, 0, 0, 0, 0, 0, 0, 0]
			entry["goods_ids"] = [0, -1, -1, -1, -1, -1, -1, -1, -1]
		var entries: Array[Dictionary] = []
		for identifier: int in GameData.TABLE_COUNTS[table_name]:
			var row: Dictionary = entry.duplicate(true)
			row["id"] = identifier
			if table_name == "persons" and identifier == 0:
				row["hero_choice_text_id"] = "ui:hero.0"
			if table_name != "trade_regions":
				row["key"] = "original:%s:%d" % [ContentPackPolicy.SINGULAR[table_name], identifier]
			if table_name == "items":
				row["permit_nation_id"] = (
					identifier - 0x23 if identifier >= 0x23 and identifier < 0x29 else -1
				)
			entries.append(row)
		documents["tables/" + table_name + ".json"] = {
			"schema": table_name, "schema_version": 1, "entries": entries
		}
	var goods: Array[Dictionary] = []
	for identifier: int in GameData.TABLE_COUNTS["goods"]:
		goods.append(
			{
				"id": identifier,
				"key": "original:goods:%d" % identifier,
				"category": 0,
				"name_text_id": "synthetic:goods"
			}
		)
	documents["tables/goods.json"] = {"schema": "goods", "schema_version": 1, "entries": goods}
	var files: Array[Dictionary] = []
	for relative: String in documents:
		var file: FileAccess = FileAccess.open(directory.path_join(relative), FileAccess.WRITE)
		file.store_string(JSON.stringify(documents[relative]))
		file.close()
		files.append({"path": relative, "sha256": PackFiles.sha256(directory.path_join(relative))})
	var manifest: Dictionary = {
		"schema": "manifest",
		"schema_version": 1,
		"data_version": "synthetic",
		"verified": true,
		"files": files,
		"sources": {"synthetic": "0".repeat(64)},
		"exceptions": [],
		"limitations": []
	}
	var file: FileAccess = FileAccess.open(directory.path_join("manifest.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	return directory


static func _sample(spec: Dictionary) -> Variant:
	if spec.has("$ref"):
		var reference: String = spec["$ref"]
		var target: Dictionary = ContentSpecs.DEFINITIONS[reference.trim_prefix("#/$defs/")]
		return _sample(target)
	if spec.has("const"):
		return spec["const"]
	if spec.has("enum"):
		var values: Array = spec["enum"]
		return values[0]
	match spec.get("type"):
		"object":
			var result: Dictionary = {}
			var properties: Dictionary = spec["properties"]
			for key: String in spec.get("required", properties.keys()):
				var field: Dictionary = properties[key]
				result[key] = _sample(field)
			return result
		"array":
			var result: Array = []
			var count: int = spec.get("minItems", 0)
			var item_spec: Dictionary = spec["items"]
			for index: int in count:
				result.append(_sample(item_spec))
			return result
		"integer":
			return spec.get("minimum", 0)
		"boolean":
			return false
		"string":
			var cells: int = spec.get("maxLength", 9)
			return "synthetic".left(cells)
	return null
