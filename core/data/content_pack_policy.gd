# #42：内容包身份及只新增迁移的纯函数；不触碰存储后端。
class_name ContentPackPolicy
extends RefCounted

const SINGULAR: Dictionary = {
	"persons": "person",
	"goods": "goods",
	"items": "item",
	"ports": "port",
	"ship_types": "ship_type",
	"discoveries": "discovery"
}


static func compare(saved: Array, installed: Array) -> Dictionary:
	var missing: Array[String] = []
	var mismatched: Array[String] = []
	var added: Array[Dictionary] = []
	var current: Dictionary = {}
	var previous: Dictionary = {}
	for row: Dictionary in installed:
		current[row["id"]] = row
	for row: Dictionary in saved:
		var identifier: String = row["id"]
		previous[identifier] = true
		if not current.has(identifier):
			missing.append(identifier)
		else:
			var old_version: String = row["version"]
			var new_version: String = current[identifier]["version"]
			if old_version.get_slice(".", 0) != new_version.get_slice(".", 0):
				mismatched.append(identifier)
	for row: Dictionary in installed:
		if not previous.has(row["id"]):
			added.append(row.duplicate(true))
	missing.sort()
	mismatched.sort()
	added.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	return {"missing": missing, "major_mismatch": mismatched, "added": added}


static func merge_initial(state: Dictionary, fragment: Dictionary) -> Dictionary:
	var result: Dictionary = state.duplicate(true)
	if not _merge(result, fragment):
		return {}
	return result


static func _merge(target: Dictionary, additions: Dictionary) -> bool:
	for key: String in additions:
		var value: Variant = additions[key]
		if not target.has(key):
			if value is Dictionary:
				var object: Dictionary = value
				target[key] = object.duplicate(true)
			elif value is Array:
				var array: Array = value
				target[key] = array.duplicate(true)
			else:
				target[key] = value
		elif value is Dictionary and target[key] is Dictionary:
			var previous: Dictionary = target[key]
			var incoming: Dictionary = value
			if not _merge(previous, incoming):
				return false
		elif value is Array and target[key] is Array:
			var rows: Array = target[key]
			var seen: Dictionary = {}
			for entry: Variant in rows:
				if not entry is Dictionary:
					return _collision(key)
				var row: Dictionary = entry
				if not RecordValidation.check(row.get("id"), {"type": "integer", "minimum": 0}, {}):
					return _collision(key)
				var identifier: int = row["id"]
				if seen.has(identifier):
					return _collision(key)
				seen[identifier] = true
			var incoming: Array = value
			for entry: Variant in incoming:
				if not entry is Dictionary:
					return _collision(key)
				var row: Dictionary = entry
				if not RecordValidation.check(row.get("id"), {"type": "integer", "minimum": 0}, {}):
					return _collision(key)
				var identifier: int = row["id"]
				if seen.has(identifier):
					return _collision(key)
				seen[identifier] = true
				rows.append(row.duplicate(true))
			rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
		else:
			return _collision(key)
	return true


static func _collision(key: String) -> bool:
	Diagnostics.error(&"packs.initial_collision", {"field": key})
	return false
