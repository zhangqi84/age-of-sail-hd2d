# MOD09:R03 / dos-v1 dispatch shared_first_match、personal_first_match。
class_name EntrySelector
extends RefCounted


## 按内容原顺序选一次；正文失败不会重试。通配阈值是原调用域，不是实体容量。
static func select(
	entries: Array,
	scope: String,
	chapter: int,
	section: int,
	trigger: Dictionary,
	enabled: bool = true,
	original: bool = true
) -> Dictionary:
	if scope == "personal" and (not enabled or (original and chapter == 255)):
		return {}
	for entry: Dictionary in entries:
		if entry["scope"] != scope or entry["chapter"] != chapter or entry["section"] != section:
			continue
		var candidate: Dictionary = entry["trigger"]
		if candidate["kind"] != trigger["kind"]:
			continue
		var expected: Dictionary = candidate["params"]
		var actual: Dictionary = trigger["params"]
		if original and candidate["kind"] == "town_context" and not expected.has("port"):
			var port: Dictionary = actual.get("port", {})
			var port_id: int = port.get("_id", -1)
			if port_id < 0 or port_id >= (130 if scope == "public" else 100):
				continue
		var matches: bool = true
		for key: String in expected:
			matches = matches and actual.has(key) and _equal(expected[key], actual[key])
		if matches:
			return entry.duplicate(true)
	return {}


## #112：JSON实体数字允许等值；不改变外围触发参数的通配规则。
static func _equal(left: Variant, right: Variant) -> bool:
	if (left is int or left is float) and (right is int or right is float):
		return left == right
	if typeof(left) != typeof(right):
		return false
	if left is Dictionary:
		var a: Dictionary = left
		var b: Dictionary = right
		if a.size() != b.size():
			return false
		for key: Variant in a:
			if not b.has(key) or not _equal(a[key], b[key]):
				return false
		return true
	if left is Array:
		var a: Array = left
		var b: Array = right
		if a.size() != b.size():
			return false
		for index: int in a.size():
			if not _equal(a[index], b[index]):
				return false
		return true
	return left == right
