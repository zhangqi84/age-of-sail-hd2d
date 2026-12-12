# 验收：无（RC-208 用户 11-09：行情表改成栏位对齐的表格，不靠比例字体的空格对齐）
extends GutTest


func _cells(text: String) -> Array:
	var result: Array = []
	for character: String in text:
		result.append({"text": character, "color": Color.WHITE})
	return result


func test_tab_rows_split_into_columns() -> void:
	assert_true(TextTable.is_row(_cells("丁香\t----\t112\t\t桂皮\t----\t153")))
	assert_false(TextTable.is_row(_cells("香料的价钱是102枚金币。")))
	var row: Array[Array] = TextTable._split(_cells("丁香\t----\t112\t\t桂皮\t----\t153"))
	var texts: Array[String] = []
	for segment: Array in row:
		texts.append(TextTable._text(segment))
	assert_eq(texts, ["丁香", "----", "112", "", "桂皮", "----", "153"] as Array[String])


func test_header_spaces_split_like_tabs() -> void:
	var row: Array[Array] = TextTable._split(_cells("商品名   卖价  买价\t\t商品名   卖价  买价"))
	var texts: Array[String] = []
	for segment: Array in row:
		texts.append(TextTable._text(segment))
	assert_eq(texts, ["商品名", "卖价", "买价", "", "商品名", "卖价", "买价"] as Array[String])
	var single: Array[Array] = TextTable._split(_cells("肉 豆蔻\t1\t2"))
	assert_eq(TextTable._text(single[0]), "肉 豆蔻", "单个空格不分栏")


func test_text_box_draws_table_and_keeps_plain_text() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var text: FormattedText = FormattedText.new()
	text.text = "香料的价钱是102枚金币。\n商品名   卖价  买价\t\t商品名   卖价  买价\n丁香\t----\t112\t\t桂皮\t----\t153\n\t\t"
	box._start(text)
	box.tick(100.0)
	assert_string_contains(box.rendered, "丁香\t----\t112")
	assert_eq(box._body.get_parsed_text().count("丁香"), 1)
