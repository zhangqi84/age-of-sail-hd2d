# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY、ACC-X-CONTENT
extends GutTest

const PATH: String = "res://core/rules/world/discovery_presentation.gd"


func _projection() -> GDScript:
	assert_true(ResourceLoader.exists(PATH), "发现卡必须使用已核名称和说明投影")
	return load(PATH) if ResourceLoader.exists(PATH) else null


## R7:M07-SUMMARY-C30：使用离线明确映射，不能把地点ID/字段content当名称或运行期算偏移。
func test_card_uses_catalog_name_and_description() -> void:
	var script: GDScript = _projection()
	if script == null:
		return
	var names: Dictionary[int, String] = {7: "fixture:site-seven-name"}
	var descriptions: Dictionary[int, String] = {7: "fixture:site-seven-description"}
	var result: Dictionary = script.call("project", 7, names, descriptions)
	var valid: bool = result.get("valid", false)
	var title: TextRef = result.get("title")
	var fields: Array = result.get("fields", [])
	assert_true(valid)
	assert_not_null(title)
	if title != null:
		assert_eq(title.id, &"fixture:site-seven-name")
	assert_eq(fields.size(), 1)
	if not fields.is_empty():
		var row: Dictionary = fields[0]
		var value: TextRef = row.get("value")
		assert_not_null(value)
		if value != null:
			assert_eq(value.id, &"fixture:site-seven-description")


## R7:M07-SUMMARY-C31：扩展内容由显式映射提供，不以原版100记录上限拒绝。
func test_extension_card_uses_its_own_text_mapping() -> void:
	var script: GDScript = _projection()
	if script == null:
		return
	var names: Dictionary[int, String] = {300: "pack:test:site-name"}
	var descriptions: Dictionary[int, String] = {300: "pack:test:site-description"}
	var result: Dictionary = script.call("project", 300, names, descriptions)
	var valid: bool = result.get("valid", false)
	var title: TextRef = result.get("title")
	assert_true(valid)
	assert_not_null(title)
	if title != null:
		assert_eq(title.id, &"pack:test:site-name")


## R7:M07-SUMMARY-C32：缺说明保持有名卡并明确诊断，不能默认为空白已完成。
func test_missing_description_is_explicitly_diagnostic() -> void:
	var script: GDScript = _projection()
	if script == null:
		return
	var names: Dictionary[int, String] = {7: "fixture:site-seven-name"}
	var descriptions: Dictionary[int, String] = {}
	var result: Dictionary = script.call("project", 7, names, descriptions)
	var valid: bool = result.get("valid", false)
	var fields: Array = result.get("fields", [])
	assert_true(valid)
	assert_eq(fields.size(), 1)
	if not fields.is_empty():
		var row: Dictionary = fields[0]
		var value: TextRef = row.get("value")
		assert_not_null(value)
		if value != null:
			assert_eq(value.id, &"ui:world.discovery_description_unbound")
