# 需求：单挑牌表版式乙“克怕折叠”（用户 11-12 选定）   验收：无（交互分镜第 16 步的界面用例，未编验收号）
# 牌表：每种牌一组张数条（你开局拿到几张、剩几张；不列对手剩余）；选中一行弹克怕卡；专属与奥义一行；已出按交锋次序。
extends GutTest


func _spec(catalog: DeckDuelCatalog) -> DeckDuelSpec:
	var spec: DeckDuelSpec = DeckDuelSpec.new()
	# 你：发到刺 2、劈 3、重劈 1、踹 1、架 2、闪 1，另有一张等级牌刺和专属牌；已出刺、劈。
	spec.hand = [
		&"thrust", &"thrust", &"slash", &"slash", &"heavy", &"kick", &"parry", &"parry", &"dodge"
	]
	spec.hand.append(&"exclusive")
	spec.extras = [&"thrust", &"exclusive"]
	spec.player_used = [catalog.card_name(&"thrust"), catalog.card_name(&"slash")]
	# 对手：另有一张等级牌刺；已出闪、专属牌“连刺”。
	spec.enemy_extras = [&"thrust"]
	spec.enemy_used = [catalog.card_name(&"dodge"), "连刺"]
	return spec


func test_counts_follow_public_cards() -> void:
	var catalog: DeckDuelCatalog = DeckDuelCatalog.load_default()
	var counts: Dictionary = HdDuelDeckTable.counts(catalog, _spec(catalog))
	# 你开局 3 张刺（手里 2 + 已出 1），剩 2。
	var thrust: Array = counts["thrust"]
	assert_eq(thrust, [3, 2], "刺：你 3 剩 2")
	var dodge: Array = counts["dodge"]
	assert_eq(dodge, [1, 1])
	var slash: Array = counts["slash"]
	assert_eq(slash, [3, 2])
	for key: Variant in counts:
		var row: Array = counts[key]
		assert_eq(row.size(), 2, "只列你自己的张数，不替玩家算对手剩几张（用户 11-09）")


func test_select_row_fills_counter_card() -> void:
	var catalog: DeckDuelCatalog = DeckDuelCatalog.load_default()
	var table: HdDuelDeckTable = HdDuelDeckTable.new()
	add_child_autofree(table)
	table.fill(catalog, _spec(catalog), 1.0)
	assert_eq(table.selected_key(), "thrust", "默认第一行")
	table.select("dodge")
	assert_eq(table.selected_key(), "dodge")
	var title: Label = table.get(&"_fly_title")
	assert_eq(title.text, catalog.card_name(&"dodge"), "克怕卡标题写招名")
	var lines: VBoxContainer = table.get(&"_fly_list")
	# 闪：克劈、重劈、踹、奥义四样，怕刺一样，加两行标题。
	assert_eq(lines.get_child_count(), 7)
	table.select("nothing")
	assert_eq(table.selected_key(), "dodge", "不在表里的键不动")


func test_specials_add_a_line() -> void:
	var catalog: DeckDuelCatalog = DeckDuelCatalog.load_default()
	var table: HdDuelDeckTable = HdDuelDeckTable.new()
	add_child_autofree(table)
	var spec: DeckDuelSpec = _spec(catalog)
	table.fill(catalog, spec, 1.0)
	var sheet: Control = table.get(&"_sheet")
	var plain: float = sheet.custom_minimum_size.y
	spec.specials = [{"side": 0, "key": &"exclusive", "name": "回身刺", "art": "", "used": false}]
	table.fill(catalog, spec, 1.0)
	assert_gt(sheet.custom_minimum_size.y, plain, "有专属、奥义时多一行")


func test_flow_records_history_and_specials() -> void:
	var catalog: DeckDuelCatalog = DeckDuelCatalog.load_default()
	var ernst: DeckDuelSide = DeckDuelSide.make(catalog, 85, 30, 0, 0)
	ernst.set_hero(&"original:person:3")
	var foe: DeckDuelSide = DeckDuelSide.make(catalog, 85, 10, 0, 0)
	var game: DeckDuelMatch = DeckDuelMatch.new(catalog, ernst, foe)
	game.distance = 1
	game.player.hand = [&"thrust", &"exclusive"]
	game.enemy.hand = [&"slash", &"slash"]
	game.play(&"thrust", &"slash")
	game.play(DeckDuelSide.FORWARD, &"slash")
	assert_eq(game.history.size(), 2, "每次交锋记一笔，走步也算")
	var first: Dictionary = game.history[0]
	var mine: Dictionary = first["player"]
	assert_eq(StringName(str(mine["key"])), &"thrust")
	var specials: Array[Dictionary] = DeckDuelFlow.specials_of(game)
	var keys: Array[String] = []
	for entry: Dictionary in specials:
		keys.append("%d:%s" % [DeckDuelCatalog.number(entry, "side", 0), entry["key"]])
	assert_eq(keys, ["0:exclusive", "0:ultimate"], "恩斯特有专属与奥义；对手只有通用奥义（圆钮），不列")
