# 需求：REQ-M09-VM   验收：无（RC-259 回归）
# RC-259（RCW-0139，DEC-ORIGINAL-TEXT-FIX，2026-11-09 用户定）：原版 6 句对主角的通用称呼写死“先生”，
# 女主角（卡特琳娜）改称“小姐”，与她 SNR2 剧情一致；男主角仍用原句。
# 用真实生成数据，卡特琳娜与若昂各走一遍这 6 句的取句处：设施问候 1（交易所）、17（酒馆）、
# 世界消息 478、480、494（学者）、宫廷 870（私掠许可证），核对取到的句子和简繁渲染出的称谓。
extends GutTest

const JOAO: int = 0
const CATALINA: int = 1
const NAME: String = "某某"
## 称“先生”的 6 句原版句子（男主角照用）。
const ORIGINAL: Array[StringName] = [
	&"dos-zh:MESSAGE.DAT:byte:0000094F",
	&"dos-zh:MESSAGE.DAT:byte:00000807",
	&"dos-zh:MESSAGE.DAT:byte:00003391",
	&"dos-zh:MESSAGE.DAT:byte:000033BF",
	&"dos-zh:MESSAGE.DAT:byte:000035D7",
	&"dos-zh:MESSAGE.DAT:byte:0000634C",
]

var _data: GameData
var _text: TextService


func before_all() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		return
	_data = GameData.load_from(directory)
	_text = TextService.load_from(directory.path_join("text"))


func test_hero_gender_comes_from_person_table() -> void:
	if not _has_data():
		return
	assert_true(_data.hero_is_female(CATALINA), "卡特琳娜标为女性")
	assert_false(_data.hero_is_female(JOAO), "若昂是男性")
	var females: Array[int] = []
	for hero: Dictionary in _data.selectable_heroes():
		var identifier: int = hero["id"]
		if _data.hero_is_female(identifier):
			females.append(identifier)
	assert_eq(females, [CATALINA] as Array[int], "原版六主角里只有卡特琳娜是女性")


func test_catalina_is_called_miss() -> void:
	await _check_hero(CATALINA, true)


func test_joao_is_still_called_sir() -> void:
	await _check_hero(JOAO, false)


func _check_hero(hero: int, female: bool) -> void:
	if not _has_data():
		return
	var expected: Array[StringName] = []
	for id: StringName in ORIGINAL:
		expected.append(HeroAddress.FEMALE[id] if female else id)
	# 世界消息与宫廷各说一句，脚本按顺序核对取到的句子（应答顺序不符即失败）。
	var script: Array[Dictionary] = []
	for index: int in [2, 3, 4, 5]:
		script.append({"expect": "show_text:" + String(expected[index]), "choose": 0})
	if not female:
		# 男主角的世界消息仍经 ui:world.message 按消息号取原句。
		for index: int in [0, 1, 2]:
			script[index]["expect"] = "show_text:ui:world.message"
	var ui: ScriptedInteraction = ScriptedInteraction.new(script, fail_test)
	var ctx: FlowContext = _ctx(hero, ui)
	var state: GameState = ctx.state
	var port: int = state.ports[0].id
	# 设施问候 17：本港有标志都置位的女侍时酒馆老板这样招呼（原版只有里斯本的卡洛塔）。
	var waitress: PubNpc = state.pub_npcs[0]
	waitress.port_id = port
	waitress.eligible = true
	waitress.excluded = true
	var pub: TextRef = FacilityGreeting.of(ctx, &"pub", port)
	assert_eq(pub.id, expected[0], "酒馆问候 17")
	# 设施问候 1：贸易名声 1000 起交易所改用带全名的问候。
	for fame: HeroFame in state.hero_fame:
		if fame.id == hero:
			fame.trade = 2000
	var market: TextRef = FacilityGreeting.of(ctx, &"market", port)
	assert_eq(market.id, expected[1], "交易所问候 1")
	var dialog: WorldDialog = WorldDialog.new(ctx, ctx.services.world as WorldService)
	for message: int in [478, 480, 494]:
		await dialog.show(message, [NAME])
	await PalaceGrantFlow._show(FacilityDialog.new(ctx), 870, [NAME])
	var shown: Array[TextRef] = [pub, market]
	shown.append_array(ui.texts)
	assert_eq(shown.size(), ORIGINAL.size(), "6 句都取到了")
	var title: String = "小姐" if female else "先生"
	var other: String = "先生" if female else "小姐"
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_text.set_locale(locale)
		for ref: TextRef in shown:
			var plain: TextRef = ref
			if ref.id == &"ui:world.message":
				# 男主角照旧按消息号取原版句（ui:world.message 的 variants），这里直接渲染那句原文。
				var message: int = ref.args[0]
				assert_true(HeroAddress.WORLD_MESSAGES.has(message), "消息号 %d" % message)
				plain = TextRef.of(HeroAddress.WORLD_MESSAGES[message], ref.args.slice(1))
			var rendered: String = _text.plain(plain)
			assert_true(title in rendered, "%s %s 称“%s”：%s" % [locale, ref.id, title, rendered])
			assert_false(other in rendered, "%s %s 不称“%s”：%s" % [locale, ref.id, other, rendered])


func _ctx(hero: int, ui: Interaction) -> FlowContext:
	var state: GameState = GameState.new_game(_data, 0)
	state.player.hero_id = hero
	state.meta.hero = hero
	var events: EventBus = EventBus.new()
	return FlowContext.new(state, _data, ui, events, Services.for_state(state, _data, events))


func _has_data() -> bool:
	if _data == null:
		pending("本机原版生成数据未配置；不计为通过")
		return false
	return true
