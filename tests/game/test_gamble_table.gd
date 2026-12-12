# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# CITY-8：酒馆赌桌只读赌博流程发给界面的文本参数画牌面与骰面；不是赌博的文本不理会，回到菜单收起。
extends GutTest


func test_blackjack_hand_follows_texts_and_dealer_opens_at_result() -> void:
	var table: GambleTable = _table()
	assert_false(table.visible)
	table.observe(TextRef.ui("pub.blackjack.start", [0xc123]))
	assert_true(table.visible)
	assert_eq(table.mode, &"blackjack")
	table.observe(TextRef.ui("pub.blackjack.first", [12]))
	assert_eq(table.player_cards, [12] as Array[int])
	table.observe(TextRef.ui("pub.blackjack.player", [[12, 13]]))
	assert_eq(table.player_cards, [12, 13] as Array[int])
	assert_false(table.dealer_open, "结算前庄家只亮背面")
	table.observe(TextRef.ui("pub.blackjack.result", [[12, 13, 2], [9, 20], 120]))
	assert_true(table.dealer_open)
	assert_eq(table.dealer_cards, [9, 20] as Array[int])
	assert_eq(table.player_cards, [12, 13, 2] as Array[int])


func test_dice_rows_keep_values_and_hold_flags_per_role() -> void:
	var table: GambleTable = _table()
	table.observe(TextRef.ui("pub.dice.start", [0xc001, 0xc002]))
	table.observe(TextRef.ui("pub.dice.hand", [2, [0, 1, 1, 3, 5], [0, 2, 2, 0, 0]]))
	table.observe(TextRef.ui("pub.dice.hand", [0, [2, 2, 4, 4, 5], [1, 1, 1, 1, 0]]))
	assert_eq(table.mode, &"dice")
	var player: Array = table.dice_rows[2]
	var values: Array[int] = player[0]
	var flags: Array[int] = player[1]
	assert_eq(values, [0, 1, 1, 3, 5] as Array[int])
	assert_eq(flags, [0, 2, 2, 0, 0] as Array[int])
	assert_true(table.dice_rows.has(0))
	assert_false(table.dice_rows.has(1), "还没掷的对手不画")


func test_other_texts_are_ignored_and_end_hides() -> void:
	var table: GambleTable = _table()
	table.observe(TextRef.ui("pub.dice.start", [1, 2]))
	table.observe(TextRef.ui("facility.message", [3]))
	assert_eq(table.mode, &"dice")
	table.end()
	assert_false(table.visible)
	assert_true(table.dice_rows.is_empty())


func test_back_to_pub_menu_closes_table() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.facility = &"pub"
	view.gamble.observe(TextRef.ui("pub.blackjack.start", [1]))
	assert_true(view.gamble.visible)
	view.current_menu = &"pub.blackjack.action"
	assert_true(view.gamble.visible, "牌局内的菜单不收起")
	view.current_menu = &"facility.pub"
	assert_false(view.gamble.visible)


func _table() -> GambleTable:
	var table: GambleTable = GambleTable.new()
	add_child_autofree(table)
	table.size = Vector2(1920, 1080)
	return table


## ART-15：进入女侍命令时女侍出现、老板压暗；回到酒馆主菜单收起。没有女侍立绘的组不出现。
func test_barmaid_shows_during_waitress_menus() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.facility = &"pub"
	view.barmaid.texture = PlaceholderTexture2D.new()
	view.current_menu = &"pub.waitress"
	assert_true(view.barmaid.visible)
	assert_ne(view.clerk.modulate, Color.WHITE, "老板压暗")
	view.current_menu = &"pub.waitress.gift"
	assert_true(view.barmaid.visible)
	view.current_menu = &"facility.pub"
	assert_false(view.barmaid.visible)
	assert_eq(view.clerk.modulate, Color.WHITE)
	view.barmaid.texture = null
	view.current_menu = &"pub.waitress"
	assert_false(view.barmaid.visible, "缺图的组不出现")


func test_barmaid_lookup_skips_missing_group() -> void:
	var art: ArtResolver = ArtResolver.new()
	assert_true(FacilityView.indexed(art, FacilityView.clerk_key(art, "barmaid", 0, &"")))
	assert_false(
		FacilityView.indexed(art, FacilityView.clerk_key(art, "barmaid", 99, &"")), "没登记的组（组 99）不出现"
	)


## 殖民地 ID 方案 C：图块组 3 先按文化区取 :3:<区>，没登记退回 :3；其他组不细分。
func test_colony_clerk_falls_back_by_culture_region() -> void:
	var art: ArtResolver = _art_with({"modern:clerk:market:3:africa": "x.png"})
	var regions: Dictionary = _regions()
	var africa: String = regions.get("africa", "")
	var americas: String = regions.get("americas", "")
	if africa.is_empty() or americas.is_empty():
		pending("culture_regions.json 里没有非洲或美洲港")
		return
	assert_eq(
		FacilityView.clerk_key(art, "market", 3, StringName(africa)),
		&"modern:clerk:market:3:africa"
	)
	assert_eq(
		FacilityView.clerk_key(art, "market", 3, StringName(americas)),
		&"modern:clerk:market:3",
		"没登记的区退回组 3"
	)
	assert_eq(
		FacilityView.clerk_key(art, "market", 0, StringName(africa)), &"modern:clerk:market:0"
	)


## 每个文化区取一个港口键。
func _regions() -> Dictionary:
	var raw: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://content/hd2d/culture_regions.json")
	)
	var ports: Dictionary = raw["ports"]
	var result: Dictionary = {}
	for key: String in ports:
		var region: String = ports[key]
		if not result.has(region):
			result[region] = key
	return result


func _art_with(assets: Dictionary) -> ArtResolver:
	var root: String = "user://test_colony_clerk"
	DirAccess.make_dir_recursive_absolute(root.path_join("shared"))
	var file: FileAccess = FileAccess.open(root.path_join("shared/index.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": assets}))
	file.close()
	return ArtResolver.new("res://data", root)
