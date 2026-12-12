# 需求：单挑甲板读招界面文案按场地说法   验收：无（RC-340 回归：港内街景的剧情单挑不说船舷）
extends GutTest


func _board() -> HdDuelDeckBoard:
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.catalog = DeckDuelCatalog.load_default()
	return board


func test_land_wording_used_ashore_when_present() -> void:
	var board: HdDuelDeckBoard = _board()
	var rows: Dictionary = board.catalog.text["ui"]
	rows["cant_back_land"] = "背靠墙边，不能退"
	assert_ne(board.catalog.say_place(board.ashore, "ui", "cant_back"), "背靠墙边，不能退", "甲板上照原句")
	board.ashore = true
	assert_eq(board.catalog.say_place(board.ashore, "ui", "cant_back"), "背靠墙边，不能退", "陆上换陆上说法")


func test_falls_back_without_land_key() -> void:
	var board: HdDuelDeckBoard = _board()
	board.ashore = true
	var rows: Dictionary = board.catalog.text["ui"]
	rows.erase("rail_left_land")
	assert_eq(
		board.catalog.say_place(board.ashore, "ui", "rail_left"),
		board.catalog.say("ui", "rail_left"),
		"没有陆上说法时照原句"
	)
