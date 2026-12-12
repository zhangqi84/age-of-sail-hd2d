# 需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
extends GutTest


func test_text_ref_line_uses_control_boundaries() -> void:
	var text: TextService = TextService.new()
	text._packages = {
		"zh_Hans":
		{
			"test:choice":
			{
				"text": "接受捐款拒绝",
				"controls": [{"at": 2, "kind": "NEWLINE"}, {"at": 4, "kind": "NEWLINE"}]
			}
		}
	}
	var ref: TextRef = TextRef.of(&"test:choice")
	ref.line = 1
	assert_eq(text.plain(ref), "捐款")


func test_lines_after_substitution_and_controls_are_rebased() -> void:
	var text: TextService = TextService.new()
	text._packages = {
		"zh_Hans":
		{
			"test:choice":
			{
				"text": "{0:s}乙丙",
				"controls":
				[
					{"at": 5, "kind": "NEWLINE"},
					{"at": 5, "kind": "COLOR", "value": 2},
					{"at": 6, "kind": "NEWLINE"}
				]
			}
		}
	}
	var ref: TextRef = TextRef.of(&"test:choice", ["长中文名"])
	assert_eq(text.plain(ref), "长中文名乙丙")
	ref.line = 0
	assert_eq(text.plain(ref), "长中文名")
	ref.line = 1
	var line: FormattedText = text.format(ref)
	assert_eq(line.text, "乙")
	assert_eq(line.controls.size(), 1)
	assert_eq(line.controls[0].at, 0)
	ref.line = 2
	assert_eq(text.plain(ref), "丙")
	ref.line = 3
	assert_eq(text.plain(ref), "")
	var found: bool = false
	for row: Dictionary in Diagnostics.history():
		if row["code"] == &"text.line_out_of_range":
			found = true
	assert_true(found)
