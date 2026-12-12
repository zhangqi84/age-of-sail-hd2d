# 需求：REQ-M02-TEXT、REQ-M06-TRADE   验收：ACC-X-CONTENT
# 界面审查 T1–T5：船型名、商品类别名、任务名绑原文，道具店价格同框，环境设定现代文案；
# 显示格式（用户 10-26 定）：全角数字转半角、金额千分位、人物全名带分隔点。
# 真实内容包只断言结构与参数，不在仓库复制原版文字。
extends GutTest


func test_fullwidth_digits_become_halfwidth_one_for_one() -> void:
	assert_eq(DisplayFormat.halfwidth_digits("花１００枚金币，３０年"), "花100枚金币，30年")
	assert_eq(DisplayFormat.halfwidth_digits("ＢＧＭ　０"), "ＢＧＭ　0", "只换数字，不动全角字母与空格")
	var service: TextService = TextService.new()
	service._packages["zh_Hans"] = {
		"t:one": {"text": "共５０枚{0:d}", "controls": []},
	}
	assert_eq(service.plain(TextRef.of(&"t:one", [7])), "共50枚7")


func test_money_placeholders_get_thousands_separators() -> void:
	assert_eq(DisplayFormat.money(1234567), "1,234,567")
	assert_eq(DisplayFormat.money(-1234), "-1,234")
	assert_eq(DisplayFormat.money(999), "999")
	assert_eq(DisplayFormat.group_digits("   12345"), "   12,345", "定宽补位保留")
	var service: TextService = TextService.new()
	service._packages["zh_Hans"] = {
		"t:after": {"text": "要{0:ld}枚金币。共{1:d}桶", "controls": []},
		"t:before": {"text": "金币：{0:5d}　{1:d}年", "controls": []},
		"t:zeros": {"text": "要交{0:d}0000枚金币。", "controls": []},
		"t:hant": {"text": "{0:ld}金幣", "controls": []},
		"t:join": {"text": "{0:s}{1:ld}{2:s}", "controls": []},
		"t:head": {"text": "就金币", "controls": []},
		"t:tail": {"text": "枚吧。", "controls": []},
		"t:advice": {"text": "一定能压价到{0:ld}枚。", "controls": []},
		"t:year": {"text": "{0:d}年", "controls": []},
		"t:range": {"text": "您想存多少（0-{0:ld}）？", "controls": []},
		"t:range2": {"text": "{0:s}号装多少水（0--{1:d}）？", "controls": []},
		"t:grouped": {"text": "（{0:,d}～{1:,d}）{2:,5d}", "controls": []},
		"ui:facility.status.money_separator": {"text": "，", "controls": []},
	}
	assert_eq(service.plain(TextRef.of(&"t:after", [12000, 1500])), "要12，000枚金币。共1500桶")
	assert_eq(service.plain(TextRef.of(&"t:before", [12345, 1517])), "金币：12，345　1517年")
	assert_eq(service.plain(TextRef.of(&"t:zeros", [5])), "要交50，000枚金币。", "字面零并入金额")
	assert_eq(service.plain(TextRef.of(&"t:hant", [1000])), "1，000金幣")
	assert_eq(service.money(2500), "2，500")
	assert_eq(service.plain(TextRef.of(&"t:range", [50000])), "您想存多少（0-50，000）？", "数量上限")
	assert_eq(service.plain(TextRef.of(&"t:range2", ["1", 1200])), "1号装多少水（0--1，200）？")
	# 拼接模板里金额前后是参数：按展开后的文字判断。
	assert_eq(
		service.plain(TextRef.of(&"t:join", [TextRef.of(&"t:head"), 3000, TextRef.of(&"t:tail")])),
		"就金币3，000枚吧。"
	)
	assert_eq(
		service.plain(TextRef.of(&"t:join", ["共", 3000, TextRef.of(&"t:tail")])),
		"共3，000枚吧。",
		"“{n}枚”只计金币，后面不接“金币”也加千分位（会计压价建议等）"
	)
	assert_eq(service.plain(TextRef.of(&"t:advice", [8302])), "一定能压价到8，302枚。")
	assert_eq(service.plain(TextRef.of(&"t:year", [1522])), "1522年", "非金额不加")
	assert_eq(
		service.plain(TextRef.of(&"t:grouped", [1200, 2000, 12345])),
		"（1，200～2，000）12，345",
		"“,”开头的格式说明不看前后文字，一律加千分位"
	)


func test_purse_splits_bars_and_coins_in_both_locales() -> void:
	var service: TextService = TextService.new()
	service._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		Diagnostics.clear()
		var bar: String = "金块" if locale == &"zh_Hans" else "金塊"
		var coin: String = "金币" if locale == &"zh_Hans" else "金幣"
		assert_eq(service.purse(49986), "4 %s 9,986 %s" % [bar, coin])
		assert_eq(service.purse(9986), "9,986 %s" % coin, "金块为 0 只写金币")
		assert_eq(service.purse(12340005), "1,234 %s 5 %s" % [bar, coin])
		assert_eq(service.purse(0), "0 %s" % coin)
		# RC-140：32 位回绕值按原版有符号显示（2³²-15 → -15 金币）。
		assert_eq(service.purse(4294967281), "-15 %s" % coin)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


## #698：酬金框提示，现薪与括号里的范围两端都带千分位。
func test_wage_prompt_groups_range_in_both_locales() -> void:
	var service: TextService = TextService.new()
	service._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		Diagnostics.clear()
		var coin: String = "金币" if locale == &"zh_Hans" else "金幣"
		var now: String = "现薪" if locale == &"zh_Hans" else "現薪"
		assert_eq(
			service.plain(TextRef.ui("wage.prompt", ["甲", 1200, 2000])),
			"甲的酬金：%s 1,200 %s（1,200～2,000）" % [now, coin]
		)
		assert_eq(
			service.plain(TextRef.ui("wage.prompt", ["甲", 300, 2000])),
			"甲的酬金：%s 300 %s（300～2,000）" % [now, coin]
		)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


func test_category_and_task_fallbacks_for_content_packs() -> void:
	var service: TextService = TextService.new()
	service._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		Diagnostics.clear()
		# 内容包新增类别、任务模式没有原文名，回落为编号与通用名，不报缺项。
		assert_true(service.plain(MarketRateFlow.category_name(10)).contains("11"))
		assert_false(service.plain(TextRef.ui("story.task_offer", [9])).is_empty())
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


func test_real_names_render_in_both_locales() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var data: GameData = GameData.load_from(directory)
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		Diagnostics.clear()
		var seen: Dictionary = {}
		for identifier: int in data.ids(&"ship_types"):
			var name: String = text.plain(data.ship_type(identifier).name)
			assert_false(name.is_empty() or name.contains(":"), "船型 %d：%s" % [identifier, name])
			seen[name] = true
		assert_eq(seen.size(), data.ids(&"ship_types").size(), "船型名互不相同")
		seen.clear()
		for category: int in 10:
			var row: String = text.plain(
				TextRef.of(MarketRateFlow.MESSAGE_151, [MarketRateFlow.category_name(category), 99])
			)
			assert_true(row.contains("99") and not row.contains("类别"), row)
			seen[row] = true
		assert_eq(seen.size(), 10)
		seen.clear()
		for mode: int in range(1, 6):
			seen[text.plain(TextRef.ui("story.task_offer", [mode]))] = true
		assert_eq(seen.size(), 5, "五种任务名互不相同")
		# A3 问题 12：道具店报价对白只留一句，带物品名、不带数字（价格在金额卡上）。
		for key: String in ["price", "offer"]:
			var quote: String = text.plain(TextRef.ui("facility.say.item_shop." + key, ["罗盘"]))
			assert_true(quote.contains("罗盘") and not quote.contains("{"), quote)
		var counter: String = text.plain(TextRef.ui("facility.say.item_shop.counter"))
		assert_false(counter.is_empty() or counter.contains("{"), counter)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


## RC-048：教会、清真寺、占卜屋、酒馆女侍的说话人称谓不再是“店员”。
func test_rc048_speaker_titles_render_in_both_locales() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		Diagnostics.clear()
		var clerk: String = text.plain(TextRef.ui("facility.clerk"))
		var seen: Dictionary = {}
		for kind: StringName in [&"church", &"church_islamic", &"fortune"]:
			var title: String = text.plain(TextRef.ui("facility.speaker", [kind]))
			assert_false(title.is_empty() or title == clerk, "%s/%s：%s" % [locale, kind, title])
			seen[title] = true
		assert_eq(seen.size(), 3, "三种称谓互不相同")
		var barmaid: String = text.plain(TextRef.ui("facility.barmaid"))
		assert_false(barmaid.is_empty() or barmaid == clerk, barmaid)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


## 用户 11-13 定“换成贴切称呼”：交易所、商会、银行、道具店、学者宅、补给港码头各有称呼；普通港码头仍是“店员”。
func test_facility_speaker_titles_replace_clerk() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text._load_directory("res://content/text/ui", true)
	var expected: Dictionary = {
		&"zh_Hans":
		{
			&"market": "商人",
			&"guild": "会长",
			&"bank": "银行家",
			&"item_shop": "店主",
			&"scholar": "管家",
			&"supply_port": "守备兵",
			&"harbor": "店员",
		},
		&"zh_Hant":
		{
			&"market": "商人",
			&"guild": "會長",
			&"bank": "銀行家",
			&"item_shop": "店主",
			&"scholar": "管家",
			&"supply_port": "守備兵",
			&"harbor": "店員",
		},
	}
	for locale: StringName in expected:
		text.set_locale(locale)
		Diagnostics.clear()
		var titles: Dictionary = expected[locale]
		for kind: StringName in titles:
			var title: String = text.plain(TextRef.ui("facility.speaker", [kind]))
			var want: String = str(titles[kind])
			assert_eq(title, want, "%s/%s" % [locale, kind])
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


## RC-294（DEC-MODERNIZE，主导 2026-11-13 定方案 B）：外语问候在显示层纠正拼写与标点，简繁相同，原版文本不动。
func test_foreign_greetings_corrected() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	var expected: Dictionary = {
		"000044F4": "Boa tarde.\nPrazer em conhecê-lo.",
		"00004534": "Buenos días.\nMe alegro de verle.",
		"0000458B": "Hi!\nNice to meet you.",
		"000045B5": "Buon giorno.\nSono lieto di\nvederla.",
		"000045FC": "Guten Tag.\nIch freue mich,\nSie zu sehen.",
	}
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		for offset: String in expected:
			# 文本框按换行控制断行（GameTextBox._apply），这里把控制位置还原成 \n 再比。
			var formatted: FormattedText = text.format(
				TextRef.of(StringName("dos-zh:MESSAGE.DAT:byte:" + offset))
			)
			var line: String = formatted.text
			for index: int in range(formatted.controls.size() - 1, -1, -1):
				var control: TextControl = formatted.controls[index]
				if control.kind == TextControl.Kind.NEWLINE:
					line = line.insert(control.at, "\n")
			var want: String = str(expected[offset])
			assert_eq(line, want, "%s/%s" % [locale, offset])


## 交易所行情按中文 MAIN 2A3A2：151 一句、表头两栏、商品左右交替。RC-208（用户 11-09）：栏位改用制表符分隔，
## 由文字框画成对齐的表格（TextTable），不再靠等宽空格补齐。
func test_market_rate_table_layout_in_both_locales() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text._load_directory("res://content/text/ui", true)
	var rows: Array[Dictionary] = [
		{"name": "甲甲", "asking": 120, "paying": 80},
		{"name": "乙", "asking": -1, "paying": 75},
		{"name": "丙丙丙", "asking": 1500, "paying": 1400},
	]
	var said: TextRef = TextRef.of(
		MarketRateFlow.MESSAGE_151, [MarketRateFlow.category_name(0), 99]
	)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		Diagnostics.clear()
		var lines: PackedStringArray = text.plain(MarketRateFlow._page(rows, said)).split("\n")
		assert_eq(lines.size(), 2 + MarketRateFlow.SCREEN_ROWS)
		assert_eq(lines[0], text.plain(said))
		var header: String = text.plain(TextRef.of(MarketRateFlow.HEADER))
		assert_eq(lines[1], header + "\t\t" + header)
		assert_eq(lines[2], "甲甲\t120\t80\t\t乙\t----\t75")
		assert_eq(lines[3], "丙丙丙\t1500\t1400\t\t")
		assert_eq(lines[4], "\t\t", "不足 4 行只剩空栏（表格里不画）")
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


## A4（用户 2026-11-14 选定；键名照线 2 清单）：结局章题副题、开场引子、跳过确认、回标题短讯、制作名单与结局短词，简繁都有。
func test_a4_ending_and_opening_copy() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text._load_directory("res://content/text/ui", true)
	var heroes: Array[String] = ["joao", "catalina", "otto", "ernst", "pietro", "ali"]
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		Diagnostics.clear()
		for kind: String in ["0", "1", "2", "3", "4", "5", "ennobled", "retired"]:
			var sub: String = text.plain(TextRef.ui("ending.chapter." + kind))
			assert_between(sub.length(), 1, 12, "%s 副题 %s" % [locale, kind])
		for hero: String in heroes:
			var lead: String = text.plain(TextRef.ui("new_game.chapter.lead." + hero))
			assert_between(lead.length(), 1, 22, "%s 引子 %s" % [locale, hero])
		for key: String in [
			"ending.skip.ask",
			"ending.skip.segment",
			"ending.skip.all",
			"ending.skip.continue",
			"title.notice.ending_save",
			"ending.credits.original",
			"ending.credits.original_body",
			"ending.credits.remake",
			"ending.credits.remake_name",
			"ending.credits.assets",
			"ending.epilogue_heading",
			"ending.save.title",
			"ending.save.note",
			"ending.save.skip",
			"ending.stats.label.duration",
		]:
			assert_false(text.plain(TextRef.ui(key)).is_empty(), "%s %s" % [locale, key])
		var dedication: String = text.plain(TextRef.ui("ending.credits.dedication"))
		assert_eq(dedication.split("\n").size(), 2, "致敬语两行")
		var ships: String = text.plain(TextRef.ui("ending.stats.value.ships", [3]))
		assert_true(ships.begins_with("3") and ships.ends_with("艘"), ships)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))
