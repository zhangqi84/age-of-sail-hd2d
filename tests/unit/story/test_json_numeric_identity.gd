# 需求：REQ-M03-STATE   验收：ACC-M03-STATE
extends GutTest


## ACC-M03-STATE-C09
func test_integer_enum_keeps_numeric_identity_after_json_load() -> void:
	var spec: Dictionary = {"type": "integer", "enum": [8, 16, 32]}
	assert_true(RecordValidation.check(8, spec, {}))
	assert_true(RecordValidation.check(8.0, spec, {}))
	assert_true(RecordValidation.check(JSON.parse_string("8"), spec, {}))
	assert_false(RecordValidation.check(8.5, spec, {}))
	assert_false(RecordValidation.check("8", spec, {}))
	assert_false(RecordValidation.check(9, spec, {}))
	assert_false(RecordValidation.check(true, {"enum": [1]}, {}))


## ACC-M03-STATE-C09
func test_unique_items_rejects_numeric_duplicates_in_nested_json() -> void:
	var spec: Dictionary = {"type": "array", "uniqueItems": true}
	assert_false(RecordValidation.check([1, 1.0], spec, {}))
	assert_false(RecordValidation.check([{"a": [1]}, {"a": [1.0]}], spec, {}))
	assert_true(RecordValidation.check([1, "1", true], spec, {}))
	assert_true(RecordValidation.check([{"a": 1}, {"a": 2}], spec, {}))
