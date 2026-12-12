# 验收：无（RC-312 P3：读档列表里自动档左侧标签被截成“自动存…”）
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


## 1280×720 与 1920×1080 下，自动档编号“自动存档 1”（简繁）整串放得下，不出省略号。
func test_auto_slot_label_fits() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var labeler: Callable = func(ref: Variant) -> String:
		if not ref is TextRef:
			return str(ref)
		var text: TextRef = ref
		return host.label(text)
	for lang: StringName in [&"zh_Hans", &"zh_Hant"]:
		host.text_service.set_locale(lang)
		for size: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
			UiScale.configure(1.0, 100, size)
			var row: Button = Button.new()
			add_child_autofree(row)
			row.size = Vector2(900, 104) * UiScale.factor / 1.5
			var status: SaveSlotStatus = SaveSlotStatus.new()
			var summary: TextRef = TextRef.ui(
				"save.empty_slot", [TextRef.ui("save.auto_slot", [1])]
			)
			HdSaveRowPaper.dress(row, summary, status, labeler, null, UiScale.factor / 1.5)
			await get_tree().process_frame
			var head: Label = row.get_node(^"HdRow").get_child(0) as Label
			var expected: String = labeler.call(TextRef.ui("save.auto_slot", [1]))
			assert_eq(head.text, expected, "编号写自动档名")
			var font: Font = head.get_theme_font(&"font")
			var wide: float = (
				font
				. get_string_size(
					head.text, HORIZONTAL_ALIGNMENT_LEFT, -1, head.get_theme_font_size(&"font_size")
				)
				. x
			)
			assert_lte(wide, head.size.x, "%s %s：“%s”放得下" % [lang, size, head.text])
