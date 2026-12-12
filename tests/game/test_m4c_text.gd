# 需求：REQ-M02-TEXT   验收：ACC-M02-TEXT、ACC-X-CONTENT
extends GutTest


func test_batch_ui_templates_load_and_format_in_both_locales() -> void:
	var service: TextService = TextService.load_from("res://content/text")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		for key: String in [
			"save.write_confirm",
			"preferences.ui_scale_percent",
			"save.corrupt_slot",
			"save.version_slot",
			"save.content_slot",
			"save.new_confirm",
			"save.list_time",
			"battle.status",
			"battle.unit_status",
			"duel.status"
		]:
			var result: String = service.plain(TextRef.ui(key, ["A", "B", "C", "D", "E", "F", "G"]))
			assert_false(result.begins_with("ui:"), key)
			assert_false("{" in result, key)
			assert_true("A" in result, key)
