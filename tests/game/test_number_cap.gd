# 验收：无（RC-099 用户亲报：银行贷款可键入超过上限的金额，确认时静默按上限放款）
# RCW-0285：键入时保留原文，首次确认纠偏，再次确认才提交。
extends HdReleaseTest


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	return host


func _ask(host: GameUi, answers: Array[Choice]) -> void:
	answers.append(await host.input_number(TextRef.ui("number.total", [1, 1]), 0, 1000))


func _type(host: GameUi, text: String) -> void:
	var edit: LineEdit = host._number.get_line_edit()
	edit.text = text
	edit.text_changed.emit(text)


func test_typing_over_maximum_clamps_and_explains() -> void:
	for typed: String in ["1001", "99999999"]:
		var host: GameUi = _host()
		var answers: Array[Choice] = []
		_ask(host, answers)
		await get_tree().process_frame
		_type(host, typed)
		var note: Label = host._list.find_child("OverMax", true, false) as Label
		assert_not_null(note)
		if note == null:
			continue
		assert_eq(host._number.get_line_edit().text, typed)
		assert_eq(roundi(host._number.value), 1000)
		assert_true(note.visible, "超过上限要写明")
		assert_string_contains(note.text, "1000")
		host._accept_edit()
		await get_tree().process_frame
		assert_true(answers.is_empty())
		assert_eq(host._number.get_line_edit().text, "1000")
		assert_false(note.visible)
		host._accept_edit()
		assert_eq(answers.size(), 1)
		if answers.size() == 1:
			assert_eq(answers[0].value, 1000)


func test_back_within_maximum_hides_note() -> void:
	var host: GameUi = _host()
	var answers: Array[Choice] = []
	_ask(host, answers)
	await get_tree().process_frame
	_type(host, "2000")
	_type(host, "500")
	var note: Label = host._list.find_child("OverMax", true, false) as Label
	assert_false(note.visible)
	assert_eq(host._number.get_line_edit().text, "500")
	host._accept_edit()
	await get_tree().process_frame
	assert_eq(answers[0].value, 500)
