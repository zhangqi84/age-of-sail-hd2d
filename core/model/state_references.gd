# K02：在构造任何模型之前验证身份集合和外键，损坏输入不产生半个会话。
class_name StateReferences
extends RefCounted
const NONE_BYTE: int = StateReferenceSpecs.NONE_BYTE


static func validate(data: Dictionary, static_targets: Dictionary = {}) -> bool:
	var targets: Dictionary = static_targets.duplicate(true)
	var uids: Dictionary = {}
	var highest: int = 0
	for key: String in StateReferenceSpecs.COLLECTIONS:
		var rows: Array = data[key]
		var identifiers: Dictionary = {}
		var slots: Dictionary = {}
		for row: Dictionary in rows:
			var identifier: int = row["uid"] if row.has("uid") else row["id"]
			if identifiers.has(identifier):
				return _error(&"duplicate_identity", key)
			identifiers[identifier] = true
			if row.has("uid"):
				if uids.has(identifier):
					return _error(&"duplicate_uid", key)
				uids[identifier] = true
				highest = maxi(highest, identifier)
				var slot: int = row["slot"]
				if slots.has(slot):
					return _error(&"duplicate_slot", key)
				slots[slot] = true
			if key == "fleets":
				var ships: Array = row["ships"]
				var ship_slots: Dictionary = {}
				for ship: Dictionary in ships:
					var uid: int = ship["uid"]
					var slot: int = ship["slot"]
					if uids.has(uid) or ship_slots.has(slot) or slot < 0 or slot >= 10:
						return _error(&"duplicate_fleet_ship", key)
					uids[uid] = true
					ship_slots[slot] = true
					highest = maxi(highest, uid)
		targets[key] = identifiers
		if ContentSpecs.ORIGINAL_COLLECTION_COUNTS.has(key):
			var original_count: int = ContentSpecs.ORIGINAL_COLLECTION_COUNTS[key]
			for identifier: int in original_count:
				if not identifiers.has(identifier):
					return _error(&"original_incomplete", key)
			for identifier: int in identifiers:
				if identifier >= original_count and identifier < 1000:
					return _error(&"original_reserved", key)
	# 固定港口引用包括 30 个补给港；经济表只有 100 条，不能混为同一个集合。
	var economic_ports: Dictionary = targets["ports"]
	var locations: Dictionary = targets["port_locations"]
	for identifier: int in economic_ports:
		if not locations.has(identifier):
			return _error(&"economic_port_without_location", "ports")
	targets["ports"] = targets["port_locations"]
	var meta: Dictionary = data["meta"]
	var next_uid: int = meta["next_uid"]
	if next_uid <= highest:
		return _error(&"next_uid", "meta")
	for key: String in StateReferenceSpecs.COLLECTIONS:
		var rows: Array = data[key]
		var model: String = StateReferenceSpecs.COLLECTIONS[key]
		for row: Dictionary in rows:
			if not _record(row, model, targets):
				return false
			if key == "fleets":
				var ships: Array = row["ships"]
				for ship: Dictionary in ships:
					if not _record(ship, "FleetShip", targets):
						return false
	for key: String in StateReferenceSpecs.SINGLETONS:
		var row: Dictionary = data[key]
		var model: String = StateReferenceSpecs.SINGLETONS[key]
		if not _record(row, model, targets):
			return false
	return true


static func _record(row: Dictionary, model: String, targets: Dictionary) -> bool:
	# TODO(needs-research): 保留空目标原始索引，不模拟原版解引用异常行为。
	if model == "Person" and row.get("fleet_link") == "dangling":
		Diagnostics.warn(&"model.dangling_fleet", {"id": row["id"], "raw": row["raw_fleet_index"]})
	if model == "FleetShip" and row.get("ship_link") == "dangling":
		Diagnostics.warn(&"model.dangling_ship", {"uid": row["uid"], "raw": row["raw_ship_index"]})
	var references: Dictionary = StateReferenceSpecs.REFERENCES[model]
	for key: String in references:
		var reference: Dictionary = references[key]
		var target: String = reference["target"]
		# 静态商品、船型、贸易区的存在域已由字段范围校验；数据包加载另校验表 ID。
		if target in ["goods", "ship_types", "trade_regions"] and not targets.has(target):
			continue
		var values: Array = []
		if reference["array"]:
			values = row[key]
		else:
			# #308：只有契约明确可选的外键才采用其声明默认；必填键保持原校验。
			values.append(
				row.get(key, reference["default"]) if reference.has("default") else row[key]
			)
		var identities: Dictionary = targets[target]
		for identifier: int in values:
			if identifier == -1 or (reference.get("none_byte", false) and identifier == NONE_BYTE):
				continue
			# 仅字段契约显式声明的原值不作实体引用；不扩大整个目标集合。
			var sentinels: Array = reference.get("sentinel_values", [])
			if sentinels.has(identifier):
				continue
			if not identities.has(identifier):
				return _error(&"dangling_reference", model + "." + key)
	return true


static func _error(reason: StringName, location: String) -> bool:
	Diagnostics.error(&"model.invalid_reference", {"reason": reason, "location": location})
	return false
