# K02/C-8：JSON 边界的结构校验；Variant 仅存在于不可信输入边界，不用于业务字段。
class_name RecordValidation
extends RefCounted


static func check(
	value: Variant, spec: Dictionary, definitions: Dictionary, path: String = "$"
) -> bool:
	if spec.has("$ref"):
		var reference: String = spec["$ref"]
		var target: Dictionary = definitions[reference.trim_prefix("#/$defs/")]
		return check(value, target, definitions, path)
	if spec.has("const") and value != spec["const"]:
		return _invalid(path, &"constant")
	if spec.has("enum"):
		var options: Array = spec["enum"]
		var found: bool = false
		for option: Variant in options:
			if equal_json(option, value):
				found = true
		if not found:
			return _invalid(path, &"enum")
	# 本项目生成器仅使用 properties/const 的 if 条件，避免探测分支产生错误日志。
	var conditions: Array = spec.get("allOf", [])
	for condition: Dictionary in conditions:
		var predicate: Dictionary = condition.get("if", {})
		var properties: Dictionary = predicate.get("properties", {})
		var matched: bool = value is Dictionary
		if matched:
			var record: Dictionary = value
			for key: String in properties:
				var expected: Dictionary = properties[key]
				matched = matched and record.get(key) == expected.get("const")
		var branch: Dictionary = condition.get("then" if matched else "else", {})
		if not check(value, branch, definitions, path):
			return false
	var kind: String = spec.get("type", "")
	if kind.is_empty():
		if value is Dictionary:
			kind = "object"
		elif typeof(value) in [TYPE_INT, TYPE_FLOAT]:
			kind = "integer"
	match kind:
		"integer":
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				return _invalid(path, &"integer_type")
			var number: float = value
			if not is_finite(number) or floor(number) != number:
				return _invalid(path, &"integer_value")
			var minimum: float = spec.get("minimum", -9007199254740991)
			var maximum: float = spec.get("maximum", 9007199254740991)
			if number < minimum or number > maximum:
				return _invalid(path, &"range")
		"boolean":
			if typeof(value) != TYPE_BOOL:
				return _invalid(path, &"boolean_type")
		"string":
			if typeof(value) != TYPE_STRING and typeof(value) != TYPE_STRING_NAME:
				return _invalid(path, &"string_type")
			var string_value: String = value
			var min_length: int = spec.get("minLength", 0)
			var max_length: int = spec.get("maxLength", 2147483647)
			if string_value.length() < min_length or string_value.length() > max_length:
				return _invalid(path, &"string_length")
			if spec.has("pattern"):
				var pattern: String = spec["pattern"]
				var expression: RegEx = RegEx.new()
				expression.compile(pattern)
				if expression.search(string_value) == null:
					return _invalid(path, &"string_pattern")
		"array":
			if not value is Array:
				return _invalid(path, &"array_type")
			var entries: Array = value
			var minimum: int = spec.get("minItems", 0)
			var maximum: int = spec.get("maxItems", 2147483647)
			if entries.size() < minimum or entries.size() > maximum:
				return _invalid(path, &"array_length")
			var element_spec: Dictionary = spec.get("items", {})
			var unique: bool = spec.get("uniqueItems", false)
			for index: int in entries.size():
				if not check(entries[index], element_spec, definitions, path + "[%d]" % index):
					return false
				if unique:
					for previous: int in index:
						if equal_json(entries[previous], entries[index]):
							return _invalid(path, &"duplicate_entry")
		"object":
			if not value is Dictionary:
				return _invalid(path, &"object_type")
			var record: Dictionary = value
			var required: Array = spec.get("required", [])
			for key: String in required:
				if not record.has(key):
					return _invalid(path + "." + key, &"missing_field")
			var properties: Dictionary = spec.get("properties", {})
			for key: Variant in record:
				if not key is String and not key is StringName:
					return _invalid(path, &"key_type")
				var field_name: String = key
				if not properties.has(field_name):
					var extra: Variant = spec.get("additionalProperties", true)
					if extra is bool and not extra:
						return _invalid(path + "." + field_name, &"unknown_field")
					if extra is Dictionary:
						var extra_spec: Dictionary = extra
						if not check(
							record[field_name], extra_spec, definitions, path + "." + field_name
						):
							return false
					continue
				var field_spec: Dictionary = properties[field_name]
				if not check(record[field_name], field_spec, definitions, path + "." + field_name):
					return false
	return true


## JSON数字无int/float类型区别；字符串、布尔值不能隐式转为数字。
static func equal_json(left: Variant, right: Variant) -> bool:
	var a: int = typeof(left)
	var b: int = typeof(right)
	if a in [TYPE_INT, TYPE_FLOAT] and b in [TYPE_INT, TYPE_FLOAT]:
		return left == right
	if a != b:
		return (
			left == right
			if a in [TYPE_STRING, TYPE_STRING_NAME] and b in [TYPE_STRING, TYPE_STRING_NAME]
			else false
		)
	if left is Array:
		var first: Array = left
		var second: Array = right
		if first.size() != second.size():
			return false
		for index: int in first.size():
			if not equal_json(first[index], second[index]):
				return false
		return true
	if left is Dictionary:
		var first: Dictionary = left
		var second: Dictionary = right
		if first.size() != second.size():
			return false
		for key: Variant in first:
			if not second.has(key) or not equal_json(first[key], second[key]):
				return false
		return true
	return left == right


static func _invalid(path: String, reason: StringName) -> bool:
	Diagnostics.error(&"data.invalid", {"path": path, "reason": reason})
	return false
