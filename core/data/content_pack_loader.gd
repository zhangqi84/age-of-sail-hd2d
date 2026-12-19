# #42：扩展包装载事务；只接受主清单已经校验过的文件。
class_name ContentPackLoader
extends RefCounted


static func merge_into(
	data: GameData, directory: String, enabled: PackedStringArray, files: Dictionary
) -> bool:
	if not files.has("packs/registry.json"):
		return _error("registry_missing")
	var registry: Dictionary = GameData._read_object(directory.path_join("packs/registry.json"))
	if not _registry_valid(registry):
		return false
	var packages: Dictionary = {}
	for identifier: String in enabled:
		if (
			identifier in ["original", "system"]
			or packages.has(identifier)
			or not registry.has(identifier)
		):
			return _error("selection")
		var path: String = "packs/%s/pack.json" % identifier
		if not files.has(path):
			return _error("header_missing")
		var header: Dictionary = GameData._read_object(directory.path_join(path))
		if not RecordValidation.check(
			header, ContentSpecs.DOCUMENTS["pack"], ContentSpecs.DEFINITIONS
		):
			return false
		if header["id"] != identifier or header["id_ranges"] != registry[identifier]:
			return _error("registration_mismatch")
		packages[identifier] = header
	var order: PackedStringArray = _order(packages)
	if order.size() != enabled.size():
		return false
	for identifier: String in order:
		var header: Dictionary = packages[identifier]
		var prefix: String = "packs/%s/" % identifier
		var documents: Dictionary = {}
		var entries: Array = header["files"]
		for entry: Dictionary in entries:
			var name: String = entry["path"]
			var path: String = prefix + name
			if not files.has(path) or documents.has(name):
				return _error("file_manifest")
			if PackFiles.sha256(directory.path_join(path)) != entry["sha256"]:
				return _error("file_sha")
			documents[name] = GameData._read_object(directory.path_join(path))
		for path: String in files:
			if (
				path.begins_with(prefix)
				and path != prefix + "pack.json"
				and not documents.has(path.trim_prefix(prefix))
			):
				return _error("unlisted_file")
		if not documents.has("text/zh_hans.json") or not documents.has("text/zh_hant.json"):
			return _error("language_missing")
		for name: String in documents:
			if name.begins_with("tables/"):
				var table: String = name.get_file().get_basename()
				var document: Dictionary = documents[name]
				if not _merge_table(data, table, document, header):
					return false
		var visible: PackedStringArray = _visible(identifier, packages)
		if not _shipyards(data, header, visible):
			return false
		for locale: String in ["zh_Hans", "zh_Hant"]:
			var catalog: Dictionary = documents["text/%s.json" % locale.to_lower()]
			if not data._pack_texts.has(locale):
				data._pack_texts[locale] = {}
			for key: String in catalog:
				if not key.begins_with(identifier + ":") or not catalog[key] is String:
					return _error("pack_text")
				data._pack_texts[locale][key] = catalog[key]
		if not _references_visible(documents, data, visible, registry):
			return _error("undeclared_reference")
		var fragment: Dictionary = documents.get("initial_state.json", {})
		for collection: String in fragment:
			if (
				collection not in ["persons", "items", "discoveries", "ports", "port_locations"]
				or not fragment[collection] is Array
			):
				return _error("initial_collection")
			var table: String = "ports" if collection == "port_locations" else collection
			var rows: Array = fragment[collection]
			for value: Variant in rows:
				if not value is Dictionary:
					return _error("initial_record")
				var row: Dictionary = value
				if not _owned(row.get("id"), table, header):
					return _error("initial_owner")
				var model: String = StateReferenceSpecs.COLLECTIONS[collection]
				var references: Dictionary = StateReferenceSpecs.REFERENCES[model]
				for field: String in references:
					var target: String = references[field]["target"]
					var values: Array = []
					if references[field]["array"]:
						if row.get(field) is Array:
							values = row[field]
					else:
						values.append(row.get(field))
					for value_id: Variant in values:
						if typeof(value_id) not in [TYPE_INT, TYPE_FLOAT]:
							return _error("reference_type")
						var entity_id: int = value_id
						if not _owner_visible(data, target, entity_id, visible):
							return _error("undeclared_initial_reference")
		var merged: Dictionary = ContentPackPolicy.merge_initial(data._initial, fragment)
		if (
			merged.is_empty()
			or not RecordValidation.check(merged, ContentSpecs.INITIAL, ContentSpecs.DEFINITIONS)
		):
			return false
		data._initial = merged
		data._pack_initials[identifier] = fragment.duplicate(true)
		data._packs.append(
			{
				"id": identifier,
				"version": header["version"],
				"sha256": PackFiles.sha256(directory.path_join(prefix + "pack.json"))
			}
		)
	return complete(data)


static func _shipyards(data: GameData, header: Dictionary, visible: PackedStringArray) -> bool:
	for row: Dictionary in header.get("shipyards", []):
		var port: int = row["port_id"]
		var ship: int = row["ship_type_id"]
		var panel: int = row["panel_model_id"]
		if (
			data._owners.get("ship_types:%d" % ship) != header["id"]
			or not _owner_visible(data, "ports", port, visible)
			or not data.pool(&"ship_types", &"original").has(panel)
			or data._panel_models.get(ship, panel) != panel
		):
			return _error("shipyard_reference")
		if not data._yard_additions.has(port):
			data._yard_additions[port] = []
		if ship in data._yard_additions[port]:
			return _error("duplicate_build_model")
		data._yard_additions[port].append(ship)
		data._panel_models[ship] = panel
	return true


static func _visible(identifier: String, packages: Dictionary) -> PackedStringArray:
	var visible: PackedStringArray = ["original", identifier]
	var pending: Array[String] = [identifier]
	while not pending.is_empty():
		var current: String = pending.pop_back()
		var requires: Dictionary = packages[current]["requires"]
		for dependency: String in requires:
			if not visible.has(dependency):
				visible.append(dependency)
				pending.append(dependency)
	return visible


static func _owner_visible(
	data: GameData, table: String, identifier: int, visible: PackedStringArray
) -> bool:
	if identifier == -1 or not ContentPackPolicy.SINGULAR.has(table):
		return true
	if not data.has_id(StringName(table), identifier):
		return false
	var owner: String = data._owners.get("%s:%d" % [table, identifier], "original")
	return visible.has(owner)


static func _references_visible(
	value: Variant, data: GameData, visible: PackedStringArray, registry: Dictionary
) -> bool:
	if value is Dictionary:
		var object: Dictionary = value
		if object.has("_id"):
			for table: String in ContentPackPolicy.SINGULAR:
				if object.get("kind") == ContentPackPolicy.SINGULAR[table]:
					if typeof(object["_id"]) not in [TYPE_INT, TYPE_FLOAT]:
						return false
					var identifier: int = object["_id"]
					if not _owner_visible(data, table, identifier, visible):
						return false
		for key: String in object:
			if key.ends_with("text_id") and object[key] is String:
				var text_id: String = object[key]
				var owner: String = text_id.get_slice(":", 0)
				if registry.has(owner) and not visible.has(owner):
					return false
			if key != "metadata" and not _references_visible(object[key], data, visible, registry):
				return false
	elif value is Array:
		var array: Array = value
		for child: Variant in array:
			if not _references_visible(child, data, visible, registry):
				return false
	return true


static func _merge_table(
	data: GameData, table: String, document: Dictionary, header: Dictionary
) -> bool:
	if (
		not data._tables.has(table)
		or document.get("schema") != table
		or document.get("schema_version") != 1
		or not document.get("entries") is Array
		or document.size() != 3
	):
		return _error("table_header")
	var rows: Array[Dictionary] = data.table(StringName(table))
	var by_id: Dictionary = {}
	for row: Dictionary in rows:
		var identity: int = row["id"]
		by_id[identity] = row
	var seen: Dictionary = {}
	var incoming: Array = document["entries"]
	for value: Variant in incoming:
		if not value is Dictionary:
			return _error("table_record")
		var row: Dictionary = value
		if not RecordValidation.check(
			row.get("id"), {"type": "integer", "minimum": 0, "maximum": 2147483647}, {}
		):
			return _error("entity_id")
		var identifier: int = row["id"]
		if seen.has(identifier):
			return _error("duplicate_id")
		seen[identifier] = true
		if by_id.has(identifier):
			if table != "trade_regions" or row.size() != 2 or not row.get("sell_prices") is Array:
				return _error("overwrite")
			var original: Dictionary = by_id[identifier]
			var prices: Array = original["sell_prices"]
			var existing: Dictionary = {}
			for price: Dictionary in prices:
				var goods_id: int = price["goods_id"]
				existing[goods_id] = true
			var additions: Array = row["sell_prices"]
			for entry: Variant in additions:
				if not entry is Dictionary:
					return _error("price_record")
				var price: Dictionary = entry
				if not _owned(price.get("goods_id"), "goods", header):
					return _error("price_owner_or_collision")
				var goods_id: int = price["goods_id"]
				if existing.has(goods_id):
					return _error("price_owner_or_collision")
				existing[goods_id] = true
				prices.append(price.duplicate(true))
			prices.sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool: return a["goods_id"] < b["goods_id"]
			)
		else:
			if not _owned(row["id"], table, header) or not row.get("key") is String:
				return _error("entity_owner")
			var key: String = row["key"]
			var owner: String = header["id"]
			var expected_prefix: String = "%s:%s:" % [owner, ContentPackPolicy.SINGULAR[table]]
			if (
				not key.begins_with(expected_prefix)
				or key.length() == expected_prefix.length()
				or data._keys.has(key)
			):
				return _error("entity_key")
			data._keys[key] = identifier
			data._owners["%s:%d" % [table, identifier]] = owner
			rows.append(row.duplicate(true))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	var assembled: Dictionary = {"schema": table, "schema_version": 1, "entries": rows}
	var spec: Dictionary = ContentSpecs.DOCUMENTS[table]
	if not RecordValidation.check(assembled, spec, ContentSpecs.DEFINITIONS):
		return false
	data._tables[table] = rows
	return true


static func _owned(value: Variant, table: String, header: Dictionary) -> bool:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var number: float = value
	if not is_finite(number) or floor(number) != number:
		return false
	var ranges: Dictionary = header["id_ranges"]
	if not ranges.has(table):
		return false
	var bounds: Array = ranges[table]
	return number >= bounds[0] and number <= bounds[1]


static func _registry_valid(registry: Dictionary) -> bool:
	if registry.has("system"):
		return _error("reserved_package")
	if not registry.has("original"):
		return _error("original_registration")
	var occupied: Dictionary = {}
	var name_pattern: RegEx = RegEx.new()
	name_pattern.compile("^[a-z][a-z0-9_]*$")
	for identifier: String in registry:
		if name_pattern.search(identifier) == null or not registry[identifier] is Dictionary:
			return _error("registration")
		var ranges: Dictionary = registry[identifier]
		for table: String in ranges:
			if not ContentPackPolicy.SINGULAR.has(table) or not ranges[table] is Array:
				return _error("range_table")
			var bounds: Array = ranges[table]
			if bounds.size() != 2:
				return _error("range_size")
			for value: Variant in bounds:
				if typeof(value) not in [TYPE_FLOAT, TYPE_INT]:
					return _error("range_type")
				var number: float = value
				if not is_finite(number) or floor(number) != number or number > 2147483647:
					return _error("range_value")
			if (
				bounds[0] > bounds[1]
				or (identifier != "original" and bounds[0] < 1000)
				or (identifier == "original" and (bounds[0] != 0 or bounds[1] != 999))
			):
				return _error("range_reserved")
			var previous: Array = occupied.get(table, [])
			for interval: Array in previous:
				if bounds[0] <= interval[1] and bounds[1] >= interval[0]:
					return _error("range_overlap")
			previous.append(bounds)
			occupied[table] = previous
	return true


static func _order(packages: Dictionary) -> PackedStringArray:
	var remaining: Array = packages.keys()
	var result: PackedStringArray = []
	for identifier: String in remaining:
		var header: Dictionary = packages[identifier]
		var requires: Dictionary = header["requires"]
		for dependency: String in requires:
			if dependency != "original" and not packages.has(dependency):
				_error("dependency_missing")
				return []
			var version: String = (
				"1.0" if dependency == "original" else packages[dependency]["version"]
			)
			var wanted: String = requires[dependency]
			if (
				version.get_slice(".", 0).to_int() != wanted.get_slice(".", 0).to_int()
				or version.get_slice(".", 1).to_int() < wanted.get_slice(".", 1).to_int()
			):
				_error("dependency_version")
				return []
	while not remaining.is_empty():
		var layer: Array[String] = []
		for identifier: String in remaining:
			var requires: Dictionary = packages[identifier]["requires"]
			var ready: bool = true
			for dependency: String in requires:
				ready = ready and not remaining.has(dependency)
			if ready:
				layer.append(identifier)
		if layer.is_empty():
			_error("dependency_cycle")
			return []
		layer.sort()
		for identifier: String in layer:
			remaining.erase(identifier)
			result.append(identifier)
	return result


static func complete(data: GameData) -> bool:
	for table: String in ["persons", "items", "discoveries", "ports"]:
		var collection: String = "port_locations" if table == "ports" else table
		var values: PackedInt32Array = []
		var rows: Array = data._initial[collection]
		for row: Dictionary in rows:
			var identifier: int = row["id"]
			values.append(identifier)
		values.sort()
		if values != data.ids(StringName(table)):
			return _error("initial_incomplete")
	var targets: Dictionary = {}
	for table: String in ["goods", "ship_types", "trade_regions"]:
		var identities: Dictionary = {}
		for identifier: int in data.ids(StringName(table)):
			identities[identifier] = true
		targets[table] = identities
	for region: Dictionary in data.table(&"trade_regions"):
		var seen: Dictionary = {}
		var prices: Array = region["sell_prices"]
		for row: Dictionary in prices:
			var identifier: int = row["goods_id"]
			if seen.has(identifier) or not data.has_id(&"goods", identifier):
				return _error("price_reference")
			seen[identifier] = true
	return StateReferences.validate(data._initial, targets)


static func _error(reason: String) -> bool:
	Diagnostics.error(&"packs.invalid", {"reason": reason})
	return false
