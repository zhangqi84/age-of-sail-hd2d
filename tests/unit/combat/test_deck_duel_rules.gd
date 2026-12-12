# 需求：单挑甲板读招（用户 2026-11-09 定 v3）   验收：无（规格 docs/design/duel-deck.md §2–§7 的规则单元）
extends GutTest

var catalog: DeckDuelCatalog


func before_all() -> void:
	catalog = DeckDuelCatalog.load_default()


func _side(level: int = 10) -> DeckDuelSide:
	return DeckDuelSide.make(catalog, 60, level, 0, 0)


func _resolve(a: StringName, b: StringName, gap: int = 1) -> Dictionary:
	return DeckDuelRules.resolve(_side(), _side(), gap, a, b)


## 字典取值先落到带类型的局部变量再比（项目把 Variant 传参当错误）。
func _is(out: Dictionary, key: String, expected: Variant, label: String = "") -> void:
	var value: Variant = out.get(key)
	if expected is bool:
		var flag: bool = value
		var want_flag: bool = expected
		assert_eq(flag, want_flag, label)
	elif expected is StringName:
		var name: StringName = value
		var want_name: StringName = expected
		assert_eq(name, want_name, label)
	else:
		var number: int = value
		var want_number: int = expected
		assert_eq(number, want_number, label)


func test_catalog_pool_is_twenty_cards() -> void:
	assert_not_null(catalog)
	assert_eq(catalog.deck().size(), 20)
	assert_eq(DeckDuelAi.EXP_TABLE.size(), 161, "exp 表从 -80 到 80")
	assert_eq(DeckDuelAi.EXP_TABLE[80], 1000)


## 贴身、都没有先手时的克制表（§3）：[行, 列, 推列方, 推行方, 行方先手, 列方先手]。
func test_clash_table_at_close_range() -> void:
	var rows: Array = [
		[&"thrust", &"slash", 2, 0, true, false],
		[&"thrust", &"parry", 0, 2, false, true],
		[&"thrust", &"dodge", 2, 0, true, false],
		[&"slash", &"heavy", 3, 0, true, false],
		[&"slash", &"kick", 3, 1, false, false],
		[&"heavy", &"parry", 5, 0, true, false],
		[&"heavy", &"heavy", 5, 5, false, false],
		[&"kick", &"parry", 3, 0, true, false],
		[&"kick", &"heavy", 1, 0, true, false],
		[&"parry", &"slash", 2, 0, true, false],
		[&"dodge", &"heavy", 0, 0, true, false],
		[&"parry", &"dodge", 0, 0, false, false],
	]
	for row: Array in rows:
		var a: StringName = row[0]
		var b: StringName = row[1]
		var out: Dictionary = _resolve(a, b)
		var label: String = "%s 对 %s" % [a, b]
		_is(out, "to_enemy", row[2], label + " 推对方")
		_is(out, "to_player", row[3], label + " 被推")
		_is(out, "adv_player", row[4], label + " 先手")
		_is(out, "adv_enemy", row[5], label + " 对方先手")


func test_distance_two_only_thrust_reaches_and_misses_give_lead() -> void:
	var thrust: Dictionary = _resolve(&"thrust", &"slash", 2)
	_is(thrust, "to_enemy", 2, "一步之外只有刺够得着")
	var miss: Dictionary = _resolve(&"heavy", &"parry", 2)
	_is(miss, "to_enemy", 0)
	_is(miss, "adv_enemy", true, "落空送给对方先手")
	var step: Dictionary = _resolve(&"thrust", &"forward", 2)
	_is(step, "to_enemy", 3, "迎着刺进步多挨 1")


func test_knockback_and_lead_speed() -> void:
	var kick: Dictionary = _resolve(&"kick", &"parry", 1)
	_is(kick, "distance", 2, "踹破架后击退 1 步")
	var a: DeckDuelSide = _side()
	a.advantage = true
	var lead: Dictionary = DeckDuelRules.resolve(a, _side(), 1, &"kick", &"slash")
	_is(lead, "to_enemy", 1, "先手的踹抢过劈")
	_is(lead, "to_player", 0)
	var even: Dictionary = DeckDuelRules.resolve(a, _side(), 1, &"slash", &"thrust")
	_is(even, "note", &"trade", "先手的劈与刺同速（原型如此），对砍")


func test_hero_cards_and_skills() -> void:
	var ernst: DeckDuelSide = _side(20)
	ernst.set_hero(&"original:person:3")
	var guard: Dictionary = DeckDuelRules.resolve(_side(), ernst, 1, &"heavy", &"exclusive")
	_is(guard, "to_player", 0, "拆招挡住重劈（不反推）")
	_is(guard, "adv_player", false, "拆招挡下后不拿先手（guard_lead 0）")
	var tags: Array = guard["effects"]
	assert_eq(tags.size(), 1, "弹专属牌标签")
	var cat: DeckDuelSide = _side(20)
	cat.set_hero(&"original:person:1")
	var twin: Dictionary = DeckDuelRules.resolve(cat, _side(), 1, &"exclusive", &"parry")
	_is(twin, "to_enemy", 1, "连刺第二段刺中 1")
	_is(twin, "to_player", 0)
	var otto: DeckDuelSide = _side(10)
	otto.set_hero(&"original:person:2")
	var wall: Dictionary = DeckDuelRules.resolve(_side(), otto, 1, &"slash", &"parry")
	_is(wall, "to_player", 5, "铁壁：反推 5")
	var alan: DeckDuelSide = _side(10)
	alan.set_hero(&"original:person:5")
	assert_eq(DeckDuelCatalog.number(alan.card(&"slash"), "speed"), 3, "疾劈：劈变快")
	assert_eq(DeckDuelCatalog.number(alan.card(&"slash"), "push"), 2, "疾劈：劈变轻（推 2）")


func test_gear_reshapes_cards() -> void:
	var holy: DeckDuelSide = _side()
	holy.equip(&"original:item:76")
	assert_eq(DeckDuelCatalog.number(holy.card(&"heavy"), "speed"), 2, "圣骑士剑：重劈变中速")
	var mura: DeckDuelSide = _side()
	mura.equip(&"original:item:73")
	var broke: Dictionary = DeckDuelRules.resolve(mura, _side(), 1, &"thrust", &"parry")
	_is(broke, "to_enemy", 2, "村正妖刀：刺带破防")
	var god: DeckDuelSide = _side()
	god.equip(&"original:item:74")
	assert_eq(god.ultimate_need(), 2)


func test_paladin_caps_each_hit_and_single_push_cap_holds() -> void:
	var wearer: DeckDuelSide = _side()
	wearer.equip(&"original:item:75")
	var striker: DeckDuelSide = DeckDuelSide.make(catalog, 100, 30, 40, 0)
	striker.set_hero(&"original:person:2")
	striker.momentum = 3
	var game: DeckDuelMatch = DeckDuelMatch.new(catalog, striker, wearer)
	game.distance = 1
	game.player.hand = [&"thrust"]
	game.enemy.hand = [&"parry"]
	var hit: Dictionary = game.play(&"ultimate", &"parry")
	_is(hit, "push_enemy", 3 * 9 * game.player_mult / 100, "圣骑士甲：雷霆一击也只被推 3 点")
	var effects: Array = hit["effects"]
	assert_true(effects.any(func(row: Dictionary) -> bool: return row["effect"] == &"hit_cap"))
	var otto: DeckDuelSide = DeckDuelSide.make(catalog, 100, 30, 40, 70)
	otto.set_hero(&"original:person:2")
	otto.equip(&"original:item:96")
	otto.momentum = 3
	var heavy: DeckDuelMatch = DeckDuelMatch.new(catalog, otto, _side(1))
	heavy.distance = 1
	heavy.exchange = 9
	heavy.player.hand = [&"thrust"]
	heavy.enemy.hand = [&"slash"]
	var blow: Dictionary = heavy.play(&"ultimate", &"slash")
	_is(blow, "push_enemy", catalog.param("single_push_cap", 80), "奥义×名器单次封顶")


func test_deal_gives_ten_each_and_visible_extras() -> void:
	var hero: DeckDuelSide = DeckDuelSide.make(catalog, 60, 30, 0, 0)
	hero.set_hero(&"original:person:0")
	hero.equip(&"original:item:26")
	var game: DeckDuelMatch = DeckDuelMatch.new(catalog, hero, _side(1))
	game.deal(GameRng.create_main(3))
	assert_eq(game.enemy.hand.size(), 10)
	assert_eq(
		game.player.extras, [&"thrust", &"thrust", &"exclusive", &"slash"] as Array[StringName]
	)
	assert_eq(game.player.hand.size(), 14, "30 级两张等级牌、专属牌、白虎多一张劈")


func test_back_step_blocked_at_the_rail() -> void:
	var game: DeckDuelMatch = DeckDuelMatch.new(catalog, _side(), _side())
	game.balance = 40
	assert_false(DeckDuelSide.BACK in game.options(game.player), "背靠船舷不能退")
	assert_true(DeckDuelSide.BACK in game.options(game.enemy))


func test_standoff_closes_in_after_two_empty_exchanges() -> void:
	var game: DeckDuelMatch = DeckDuelMatch.new(catalog, _side(), _side())
	game.balance = 120
	game.player.hand = [&"thrust"]
	game.enemy.hand = [&"thrust"]
	game.play(&"back", &"back")
	assert_eq(game.distance, 3)
	game.play(&"forward", &"back")
	assert_eq(game.distance, 1, "连续两次谁都没推到谁：逼回贴身")
	assert_eq(game.balance, 120)
	assert_true(game.player.advantage, "进步的一方拿先手")


func test_attack_moves_pick_kick_animation() -> void:
	assert_eq(DeckDuelFlow.attack_move(catalog.card(&"thrust")), 0, "刺播劈刺")
	assert_eq(DeckDuelFlow.attack_move(catalog.card(&"slash")), 1, "劈播横斩")
	assert_eq(DeckDuelFlow.attack_move(catalog.card(&"heavy")), 2, "重劈播力劈")
	assert_eq(DeckDuelFlow.attack_move(catalog.card(&"kick")), 3, "踹播前蹬（attack_kick）")


## 算无遗策同分选牌（v3 设计细化，主导 11-12 定）：估值相同先出基础牌、留住专属牌，再出张数多的，
## 张数也相同按理牌顺序；估值高的照旧优先。
func test_auto_pick_ties_keep_exclusive() -> void:
	var ernst: DeckDuelSide = DeckDuelSide.make(catalog, 85, 30, 0, 0)
	ernst.set_hero(&"original:person:3")
	var cat: DeckDuelSide = DeckDuelSide.make(catalog, 85, 22, 0, 0)
	cat.set_hero(&"original:person:1")
	var game: DeckDuelMatch = DeckDuelMatch.new(catalog, ernst, cat)
	game.distance = 1
	game.enemy.advantage = true
	# 录像里那一手：没有架、闪，对手先手出刺，每张都输一样多。
	game.player.hand = [
		&"exclusive",
		&"thrust",
		&"thrust",
		&"thrust",
		&"thrust",
		&"slash",
		&"slash",
		&"slash",
		&"slash",
		&"slash",
		&"heavy",
		&"heavy",
		&"kick"
	]
	assert_eq(game.auto_pick(game.player, &"thrust"), &"slash", "同分出张数最多的劈，不用专属牌")
	game.player.hand = [&"exclusive", &"slash", &"slash", &"thrust", &"thrust"]
	assert_eq(game.auto_pick(game.player, &"thrust"), &"thrust", "张数相同按理牌顺序")
	game.player.hand = [&"exclusive", &"slash", &"slash", &"slash", &"parry"]
	assert_eq(game.auto_pick(game.player, &"thrust"), &"parry", "能克的照旧优先")
	game.player.hand = [&"exclusive"]
	assert_eq(game.auto_pick(game.player, &"thrust"), &"exclusive", "只剩专属牌时照出")


## 算无遗策换牌（用户 11-12 定演出：先翻奥义牌面再换牌）：结果带上换牌前的奥义牌名，规则照旧。
func test_auto_ultimate_reports_shown_name() -> void:
	var ernst: DeckDuelSide = DeckDuelSide.make(catalog, 100, 30, 40, 0)
	ernst.set_hero(&"original:person:3")
	ernst.momentum = 3
	var secret: String = str(ernst.card(&"ultimate").get("name", ""))
	var game: DeckDuelMatch = DeckDuelMatch.new(catalog, ernst, _side())
	game.distance = 1
	game.player.hand = [&"thrust", &"kick"]
	game.enemy.hand = [&"parry"]
	var hit: Dictionary = game.play(&"ultimate", &"parry")
	_is(hit, "player_action", &"ultimate")
	var shown: String = hit["player_shown"]
	var enemy_shown: String = hit["enemy_shown"]
	var actual: Dictionary = hit["player_card"]
	assert_eq(shown, secret, "亮牌先翻奥义牌面")
	assert_eq(enemy_shown, "", "对手没换牌")
	assert_ne(str(actual.get("name", "")), secret, "结算按换成的那张")
	var plain: DeckDuelMatch = DeckDuelMatch.new(catalog, _side(), _side())
	plain.distance = 1
	plain.player.hand = [&"kick"]
	plain.enemy.hand = [&"parry"]
	var normal: Dictionary = plain.play(&"kick", &"parry")
	var none: String = normal["player_shown"]
	assert_eq(none, "", "普通出牌不换牌")
