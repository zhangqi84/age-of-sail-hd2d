# gdlint: disable=max-public-methods
# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest

var ui: FacilityInteraction


class ReplacingInteraction:
	extends FacilityInteraction
	var replace: Callable
	var replace_number: bool = false

	func choose(menu: MenuSpec) -> Choice:
		var answer: Choice = super.choose(menu)
		if not replace_number and replace.is_valid():
			replace.call()
		return answer

	func input_number(ref: TextRef, minimum: int, maximum: int) -> Choice:
		var answer: Choice = super.input_number(ref, minimum, maximum)
		if replace_number and replace.is_valid():
			replace.call()
		return answer


class LoadingInvestigation:
	extends FleetService

	func run_pub_investigation(ctx: FlowContext, _npc_id: int) -> FlowResult:
		await ctx.ui.show_text(TextRef.ui("fixture.investigation.load"))
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


class LoadingPubStory:
	extends StoryService
	var load_at_hint: bool = true

	func run_pub_treat_hint(ctx: FlowContext, _port_id: int) -> FlowResult:
		if load_at_hint:
			await ctx.ui.show_text(TextRef.ui("fixture.treat.hint_load"))
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		var result: FlowResult = FlowResult.make()
		result.data["handled"] = false
		return result

	func run_pub_invitation(ctx: FlowContext) -> FlowResult:
		await ctx.ui.show_text(TextRef.ui("fixture.treat.invitation_load"))
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


func context(gift: bool = false) -> FlowContext:
	var package: String = SyntheticData.write_package()
	if gift:
		var path: String = package.path_join("tables/items.json")
		var document: Dictionary = JSON.parse_string(PackFiles.read_text(path))
		document["entries"][0]["category"] = 10
		FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(document))
		var manifest_path: String = package.path_join("manifest.json")
		var manifest: Dictionary = JSON.parse_string(PackFiles.read_text(manifest_path))
		for row: Dictionary in manifest["files"]:
			if row["path"] == "tables/items.json":
				row["sha256"] = PackFiles.sha256(path)
		FileAccess.open(manifest_path, FileAccess.WRITE).store_string(JSON.stringify(manifest))
	var data: GameData = GameData.load_from(package)
	# SyntheticData只含核心表；沿既有test_pub_flow显式装配正常饮品前置。
	data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


## R7:M06-SERVICE-R7-PUB-01：候选必须同时匹配港口和flag，不能把资格数当在场数。
## ACC-M06-DISPATCH-C12
func test_waitress_reachable_only_at_first_eligible_current_port() -> void:
	var ctx: FlowContext = context()
	for npc: PubNpc in ctx.state.pub_npcs:
		npc.eligible = false
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.eligible = true
	npc.excluded = false
	npc.port_id = 0
	assert_true(FacilityMenuFlow.command_enabled(ctx, &"pub", &"waitress", 0))
	assert_false(FacilityMenuFlow.command_enabled(ctx, &"pub", &"waitress", 1))


## R7:X-STAGED-CANCEL-R7-PUB-02：菜单FF保留一次入口费。
## ACC-M06-SERVICE-C10
func test_waitress_cancel_keeps_single_entry_payment() -> void:
	var ctx: FlowContext = context()
	ctx.state.pub_npcs[0].eligible = true
	ctx.state.pub_npcs[0].excluded = false
	ctx.state.pub_npcs[0].port_id = 0
	ctx.state.player.money = 100
	ui.choices = [Choice.cancel()]
	await PubWaitressFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 90)


## R7:M06-SERVICE-R7-PUB-03：旅馆Meet采用与酒馆相同R8/R4，无额外费用。
## ACC-M06-SERVICE-C09
func test_lodge_meet_uses_fixed_two_draws() -> void:
	var ctx: FlowContext = context()
	var person: Person = ctx.state.person(1)
	person.port_id = 0
	person.fleet_interaction_eligible = true
	person.pub_visible = false
	person.fleet_link = Person.FleetLink.NONE
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0])
	ctx.rng.main = rng
	var before: int = ctx.state.player.money
	ui.choices = [Choice.answer(1), Choice.answer(0), Choice.cancel(), Choice.cancel()]
	await LodgeGossipFlow.run(ctx, 0)
	assert_eq(rng.bounds, [8, 4])
	assert_eq(ctx.state.player.money, before)
	assert_null(ui.menus[0].options[0].note, "不在船队的人不加附注")


## RC-068：中文2DCC9..2DCEA，已在我方舰队的人仍列在名单里，选中不开子菜单，
## 主随机R3选MESSAGE69..71一句后回名单。
## ACC-M06-SERVICE-C09
func test_lodge_own_crew_answers_one_of_three_lines() -> void:
	var ctx: FlowContext = context()
	var person: Person = ctx.state.person(1)
	person.port_id = 1
	person.fleet_interaction_eligible = true
	person.pub_visible = false
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = ctx.state.player_fleet().uid
	assert_true(LodgeGossipFlow.candidates(ctx, 0).has(1))
	var rng: TestSequenceRng = TestSequenceRng.new([2])
	ctx.rng.main = rng
	ui.choices = [Choice.answer(1), Choice.cancel()]
	await LodgeGossipFlow.run(ctx, 0)
	assert_eq(rng.bounds, [3])
	assert_eq(ui.texts.size(), 1)
	assert_eq(ui.texts[0].id, LodgeGossipFlow.CREW_REPLIES[2])
	# DEC-MODERNIZE（RC-068）：名单上这人名后标“（已在船队）”，选中后的行为不变。
	var option: MenuOption = ui.menus[0].options[0]
	assert_eq(option.label.id, person.first_name.id, "名字照旧")
	assert_eq(option.note.id, &"ui:lodge.in_fleet", "附注另给，界面用次要色画")


## R7:M06-SERVICE-R7-PUB-04：相等抽签失败，低一成功后增长；不受故事token影响。
## ACC-M06-SERVICE-C10
func test_chat_uses_strict_old_favor_and_preference_increment() -> void:
	for preference: int in 4:
		var npc: PubNpc = PubNpc.new()
		npc.level = preference
		npc.favor = 20
		assert_eq(PubWaitressRules.chat(npc, 20), 403)
		assert_eq(npc.favor, 20)
		assert_eq(PubWaitressRules.chat(npc, 19), 405 + preference)
		assert_eq(npc.favor, 22 if preference < 2 else 24)
		npc.favor = 99
		PubWaitressRules.chat(npc, 0)
		assert_eq(npc.favor, 100)


## R7:M06-SERVICE-R7-PUB-05：先截10再按偏好双倍。
## ACC-M06-SERVICE-C10
func test_gift_all_preferences_and_categories() -> void:
	var expected: Array[int] = [20, 10, 10, 20, 10, 10, 20, 20]
	var index: int = 0
	for preference: int in 4:
		for category: int in [10, 11]:
			assert_eq(PubWaitressRules.gift_bonus(preference, category, 100), expected[index])
			index += 1
	assert_eq(PubWaitressRules.gift_bonus(0, 10, 1), 2)
	assert_eq(PubWaitressRules.gift_bonus(2, 10, 1), 1)


## R7:M06-SERVICE-R7-PUB-06：token跨人物共享，偏好2会重开，非每女侍一个token。
## ACC-M06-SERVICE-C10
func test_story_token_is_shared_and_high_preference_reopens_it() -> void:
	var ctx: FlowContext = context()
	var first: PubNpc = PubNpc.new()
	var second: PubNpc = PubNpc.new()
	PubWaitressRules.story(ctx.state, first, 19)
	PubWaitressRules.story(ctx.state, second, 19)
	assert_eq([first.favor, second.favor], [2, 0])
	second.level = 2
	PubWaitressRules.story(ctx.state, second, 19)
	assert_eq(second.favor, 4)
	assert_true(ctx.state.daily.action_condition_64)


## R7:M06-SERVICE-R7-PUB-07：中文故事消费90条，不混入情报100项。
func test_story_candidates_exclude_original_ninety_and_above() -> void:
	var ctx: FlowContext = context()
	for site: DiscoveryState in ctx.state.discoveries:
		site.discovered = true
		site.excluded = false
	ctx.state.discoveries[2].excluded = true
	var candidates: Array[int] = PubWaitressFlow.story_candidates(ctx)
	assert_eq(candidates.size(), 89)
	assert_true(candidates.has(89))
	assert_false(candidates.has(90))
	assert_false(candidates.has(2))


## R7:M06-SERVICE-R7-PUB-08：旧指针未闭合时普通候选不能代替旧指针，也不收费。
func test_special_hero_preserves_entry_fee() -> void:
	var ctx: FlowContext = context()
	ctx.services.economy.hero().national_command_modifier = true
	ctx.state.pub_npcs[0].eligible = true
	ctx.state.pub_npcs[0].port_id = 0
	ctx.state.player.money = 100
	await PubWaitressFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 100)


## R7:X-STAGED-CANCEL-R7-PUB-09：故事取消、话题取消后回主菜单，不重复收入口钱。
func test_nested_cancels_do_not_repeat_entry_fee_or_draw_rng() -> void:
	var ctx: FlowContext = context()
	ctx.state.pub_npcs[0].eligible = true
	ctx.state.pub_npcs[0].excluded = false
	ctx.state.pub_npcs[0].port_id = 0
	ctx.state.discoveries[0].discovered = true
	ctx.state.player.money = 100
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	ui.choices = [
		Choice.answer(0), Choice.cancel(), Choice.answer(3), Choice.cancel(), Choice.cancel()
	]
	await PubWaitressFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 90)
	assert_eq(rng.bounds, [])


## RC-075 / 中文2C628..2C67E、2BBE6、2BCA1：讲见闻、没礼物可送、询问消息时右下画女侍（7EAC），
## 子动作回来后关窗；讲见闻在说139h之前先弹所讲发现物的卡片。
func test_waitress_portrait_and_story_discovery_card() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.eligible = true
	npc.excluded = false
	npc.port_id = 0
	npc.level = 0
	ctx.state.discoveries[0].discovered = true
	ctx.state.discoveries[0].excluded = false
	ctx.state.player.money = 100
	ui.choices = [
		Choice.answer(0),
		Choice.answer(ctx.state.discoveries[0].id),
		Choice.answer(1),
		Choice.answer(1),
		Choice.answer(3),
		Choice.cancel(),
		Choice.cancel()
	]
	await PubWaitressFlow.run(ctx, 0)
	var shown: Array[Array] = []
	for entry: Array in ui.portraits:
		shown.append([entry[0], entry[1]])
	var waitress: Array = [DialogPortrait.Kind.WAITRESS, npc.id]
	var closed: Array = [DialogPortrait.Kind.NONE, -1]
	# A3 酒-10：每次回到女侍菜单先画女侍说问候（菜单下对白框），动作之后照旧关窗；所以画、关成对交替。
	assert_true(shown.size() >= 8)
	for index: int in shown.size():
		assert_eq(shown[index], waitress if index % 2 == 0 else closed)
	var ids: Array[StringName] = []
	for menu: MenuSpec in ui.menus:
		ids.append(menu.id)
	var story: int = ids.find(&"pub.waitress.story")
	assert_true(story >= 0)
	assert_eq(ids[story + 1], &"pub.waitress.discovery", "选好见闻后先弹发现物卡")
	var card: InfoPanelSpec = ui.menus[story + 1]
	assert_eq(card.discovery_id, ctx.state.discoveries[0].id)
	var spoken: Array[TextRef] = ui.texts.filter(
		func(ref: TextRef) -> bool: return ref.id == PubText.message(313).id
	)
	assert_eq(spoken.size(), 1, "卡片之后说139h")


## R7:M06-SERVICE-R7-PUB-14：送重复礼物删除首同ID；确认拒绝无写，再选才成交。
func test_gift_refusal_then_success_removes_first_matching_bag_slot() -> void:
	var ctx: FlowContext = context(true)
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.eligible = true
	npc.excluded = false
	npc.port_id = 0
	npc.level = 0
	npc.favor = 79
	ctx.state.items[0].rating_or_discovery = 100
	ctx.state.party.item_ids[0] = 0
	ctx.state.party.item_ids[2] = 0
	ctx.state.player.money = 100
	ui.choices = [
		Choice.answer(1),
		Choice.answer(0),
		Choice.answer(0),
		Choice.answer(0),
		Choice.answer(1),
		Choice.cancel()
	]
	await PubWaitressFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 90)
	assert_eq(npc.favor, 99)
	assert_eq([ctx.state.party.item_ids[0], ctx.state.party.item_ids[2]], [-1, 0])


## R7:X-STAGED-CANCEL-R7-PUB-15：数字选择后服务换代优先LOAD，旧新状态都不能付款。
func test_treat_service_replacement_at_number_prevents_payment() -> void:
	var ctx: FlowContext = context()
	var interaction: ReplacingInteraction = ReplacingInteraction.new()
	interaction.replace_number = true
	interaction.choices = [Choice.answer(1)]
	interaction.replace = func() -> void:
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
	ctx.ui = UiPort.new(interaction, ctx.rng)
	var before: int = ctx.state.player.money
	var result: FlowResult = await PubTreatFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ctx.state.player.money, before)
	interaction.replace = Callable()


## R7:X-STAGED-CANCEL-R7-PUB-16：女侍子菜单返回换代后，不能取R50或写favor。
func test_waitress_service_replacement_prevents_chat_draw() -> void:
	var ctx: FlowContext = context()
	ctx.state.pub_npcs[0].eligible = true
	ctx.state.pub_npcs[0].excluded = false
	ctx.state.pub_npcs[0].port_id = 0
	ctx.state.player.money = 100
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var interaction: ReplacingInteraction = ReplacingInteraction.new()
	interaction.choices = [Choice.answer(3)]
	interaction.replace = func() -> void:
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
	ctx.ui = UiPort.new(interaction, ctx.rng)
	var result: FlowResult = await PubWaitressFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(rng.bounds, [])
	assert_eq(ctx.state.player.money, 90)
	assert_false(ctx.state.daily.action_condition_64)
	interaction.replace = Callable()


## R7:M06-SERVICE-R7-PUB-10：国家门每国先抽R3，首命中即止，无fallback。
## ACC-M06-SERVICE-C09
func test_nation_scan_stops_at_first_valid_nonzero_draw() -> void:
	var ctx: FlowContext = context()
	ctx.services.economy.hero().luck = 100
	ctx.state.nations[0].strategy_mode = 3
	ctx.state.nations[1].strategy_mode = 7
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0, 1])
	ctx.rng.main = rng
	await PubTreatRumorFlow.run(ctx, 0, 0)
	assert_eq(rng.bounds, [200, 3, 3])
	assert_eq(ui.texts[-1].id, &"dos-zh:MESSAGE.DAT:byte:00000B1F")


## R7:M06-SERVICE-R7-PUB-11：最小/最大strength低16位，不夹成现代正数。
func test_fallback_bound_preserves_word_arithmetic() -> void:
	assert_eq(PubTreatRumorFlow.fallback_bound(0), 1300)
	assert_eq(PubTreatRumorFlow.fallback_bound(100), 100)
	assert_eq(PubTreatRumorFlow.fallback_bound(10000), 12372)


## R7:X-STAGED-CANCEL-R7-PUB-12：提示await替换owner之后不进入随机尾部。
func test_treat_reply_load_does_not_draw_rng() -> void:
	var ctx: FlowContext = context()
	ctx.state.player.money = 100
	var old: GameState = ctx.state
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	ui.choices = [Choice.answer(1)]
	ui.on_show = func() -> void: ctx.state = GameState.from_dict(old.to_dict())
	var result: FlowResult = await PubTreatFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(rng.bounds, [0x3FFF, 7], "请客 2AFF1 随机脸：R(3FFFh)、7CB9 的 R(7)")
	ui.on_show = Callable()


## R7:M06-SERVICE-R7-PUB-13：mode5不额外要求V18非0，handled抑制所有随机。
func test_treat_mode_five_zero_v18_handles_hint_without_rng() -> void:
	var ctx: FlowContext = context()
	ctx.state.story.public_phase = 1
	var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
	bank.write(&"v6", 5)
	bank.write(&"v17", 0)
	bank.write(&"v18", 0)
	ctx.state.person(0).port_id = 0
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var before: Dictionary = ctx.state.story.to_dict()
	var result: FlowResult = await PubTreatHintFlow.run(ctx, 0)
	var handled: bool = result.data["handled"]
	assert_true(handled)
	assert_eq(ctx.state.story.to_dict(), before)
	assert_eq(rng.bounds, [])


## STORY-13（中文2fd9:5f2a..5f3e→2A5B4）：请客提示 600 后同框接港口经纬度，与测量同式、不量化；
## 页数不变（599、600+坐标、601 三次显示），不抽随机。
func test_treat_hint_appends_port_coordinates_after_600() -> void:
	var ctx: FlowContext = context()
	ctx.state.story.public_phase = 1
	var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
	bank.write(&"v6", 5)
	bank.write(&"v17", 0)
	bank.write(&"v18", 0)
	ctx.state.person(0).port_id = 0
	var port: PortDef = ctx.data.port(0)
	var expected: Dictionary = ItemUseRules.measure_reading(
		Vector2i(port.world_x, port.world_y), 1, 0
	)
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	await PubTreatHintFlow.run(ctx, 0)
	assert_eq(ui.texts.size(), 3)
	var location: TextRef = ui.texts[1]
	assert_eq(location.id, &"ui:item.concat")
	var lead: TextRef = location.args[0]
	var reading: TextRef = location.args[1]
	var latitude: TextRef = reading.args[0]
	var longitude: TextRef = reading.args[1]
	assert_eq(lead.id, PubText.message(600).id)
	var lat_code: int = expected["latitude_message"]
	var lon_code: int = expected["longitude_message"]
	var lat_id: String = ItemUseFlow.MEASURE_MESSAGES[lat_code]
	var lon_id: String = ItemUseFlow.MEASURE_MESSAGES[lon_code]
	var lat_value: int = expected["latitude"]
	var lon_value: int = expected["longitude"]
	assert_eq(String(latitude.id), lat_id)
	assert_eq(latitude.args, [lat_value])
	assert_eq(String(longitude.id), lon_id)
	assert_eq(longitude.args, [lon_value])
	# 原版换算抽样：里斯本 (120,358) 为北纬39度西经9度。
	var lisbon: Dictionary = ItemUseRules.measure_reading(Vector2i(120, 358), 1, 0)
	assert_eq(
		[
			lisbon["latitude_message"],
			lisbon["latitude"],
			lisbon["longitude_message"],
			lisbon["longitude"]
		],
		[126, 39, 129, 9]
	)
	assert_eq(rng.bounds, [])


## R7:M06-SERVICE-R7-PUB-17：Economy相等进货物，严格大于才进港口；非rank。
## ACC-M06-SERVICE-C09
func test_fallback_equal_economy_selects_goods_with_conditional_region_draws() -> void:
	var ctx: FlowContext = context()
	ctx.services.economy.hero().luck = 0
	ctx.state.inventories[0].cargo_goods_ids[0] = 0
	var rng: TestSequenceRng = TestSequenceRng.new([199, 500, 0, 0, 1])
	ctx.rng.main = rng
	await PubTreatRumorFlow.run(ctx, 0, 0)
	assert_eq(rng.bounds, [200, 1300, 10, 5, 8])
	assert_eq(ui.texts[0].id, &"dos-zh:MESSAGE.DAT:byte:00006081")


## R7:M06-SERVICE-R7-PUB-18：港口十次全部已知静默；保持地图状态。
func test_port_rumor_retries_ten_pairs_then_silently_returns() -> void:
	var ctx: FlowContext = context()
	for port: PortLocation in ctx.state.port_locations:
		port.known = true
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var before: Dictionary = ctx.state.to_dict()
	await PubTreatRumorFlow.port_rumor(FacilityDialog.new(ctx), 0)
	assert_eq(rng.bounds, [5, 2, 5, 2, 5, 2, 5, 2, 5, 2, 5, 2, 5, 2, 5, 2, 5, 2, 5, 2])
	assert_eq(ui.texts.size(), 0)
	assert_eq(ctx.state.to_dict(), before)


## R7:M06-SERVICE-R7-PUB-19：共用Gossip按全表ID取首合格者，不筛pub_visible。
## ACC-M06-SERVICE-C09
func test_gossip_uses_first_eligible_person_and_original_parameter_order() -> void:
	var ctx: FlowContext = context()
	for person: Person in ctx.state.persons:
		person.fleet_interaction_eligible = false
	ctx.state.person(1).fleet_interaction_eligible = true
	ctx.state.person(1).pub_visible = false
	ctx.state.person(1).port_id = 2
	ctx.state.person(1).last_name_text_id = "fixture:surname:first"
	ctx.state.person(2).fleet_interaction_eligible = true
	ctx.state.person(2).port_id = 2
	ctx.state.person(2).last_name_text_id = "fixture:surname:second"
	var rng: TestSequenceRng = TestSequenceRng.new([3, 1])
	ctx.rng.main = rng
	await PubGossipFlow.run(ctx, 0, 1)
	assert_eq(rng.bounds, [8, 4])
	assert_eq(ui.texts[0].id, &"dos-zh:MESSAGE.DAT:byte:00003F58")
	var surname: TextRef = ui.texts[0].args[1]
	assert_eq(surname.id, &"fixture:surname:first")


## R7:M06-SERVICE-R7-PUB-20：任务提示已接（STORY-27）：mode12直接进委托调查，不改任务变量。
func test_waitress_public_hint_mode_twelve_opens_investigation_request() -> void:
	var ctx: FlowContext = context()
	ctx.state.pub_npcs[0].eligible = true
	ctx.state.pub_npcs[0].excluded = false
	ctx.state.pub_npcs[0].port_id = 0
	ctx.state.player.money = 100
	ctx.state.story.public_phase = (12 << 8) | 1  # D5E/D5F均非零；V6不是女侍门。
	StoryVars.new(ctx.state.story, &"public").write("v6", 12)
	var before: Dictionary = ctx.state.story.to_dict()
	Diagnostics.clear()
	ui.choices = [Choice.answer(3), Choice.answer(0), Choice.cancel()]
	await PubWaitressFlow.run(ctx, 0)
	var opened: bool = false
	for menu: MenuSpec in ui.menus:
		opened = opened or menu.id == &"pub.investigation.nation"
	assert_true(opened)
	for row: Dictionary in Diagnostics.history():
		var code: StringName = row["code"]
		assert_ne(code, &"pub.waitress_quest_hint_unresolved")
	assert_eq(ctx.state.story.to_dict(), before)


## R7:X-STAGED-CANCEL-R7-PUB-21：调查服务明确返回LOAD时不再打开女侍菜单。
func test_waitress_propagates_investigation_load_result() -> void:
	var ctx: FlowContext = context()
	ctx.state.pub_npcs[0].eligible = true
	ctx.state.pub_npcs[0].excluded = false
	ctx.state.pub_npcs[0].port_id = 0
	ctx.state.player.money = 100
	ctx.services.fleet = LoadingInvestigation.new(ctx.state, ctx.data, ctx.events)
	ui.choices = [Choice.answer(2), Choice.cancel()]
	var result: FlowResult = await PubWaitressFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ui.menus.size(), 1)
	assert_eq(ctx.state.player.money, 90)


## R7:X-STAGED-CANCEL-R7-PUB-22：提示返回LOAD但身份未换，也必须透传而非OK。
func test_treat_propagates_explicit_hint_load_without_owner_replacement() -> void:
	await assert_story_load(true)


## R7:X-STAGED-CANCEL-R7-PUB-23：邀请返回LOAD但身份未换，也必须透传而非OK。
func test_treat_propagates_explicit_invitation_load_without_owner_replacement() -> void:
	await assert_story_load(false)


func assert_story_load(at_hint: bool) -> void:
	var ctx: FlowContext = context()
	ctx.state.player.money = 100
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var story: LoadingPubStory = LoadingPubStory.new()
	story.load_at_hint = at_hint
	ctx.services.story = story
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	ui.choices = [Choice.answer(1)]
	var result: FlowResult = await PubTreatFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_same(ctx.state, owner)
	assert_same(ctx.services, services)
	assert_eq(ctx.state.player.money, 97)
	assert_eq(rng.bounds, [0x3FFF, 7], "请客 2AFF1 随机脸：R(3FFFh)、7CB9 的 R(7)")


## RC-075：中文2BBB0，没有可讲的见闻时女侍说MESSAGE312，不进列表、不改好感。
## ACC-M06-SERVICE-C10
func test_waitress_story_without_discoveries_speaks_312() -> void:
	var ctx: FlowContext = context()
	for site: DiscoveryState in ctx.state.discoveries:
		site.discovered = false
	var npc: PubNpc = ctx.state.pub_npcs[0]
	var before: int = npc.favor
	await PubWaitressFlow.stories(FacilityDialog.new(ctx), npc)
	assert_eq(ui.texts.size(), 1)
	assert_eq(ui.texts[0].id, PubText.message(312).id)
	assert_eq(npc.favor, before)


## RC-075：中文2BC03..2BC2E，讲完见闻先说313；好感二级以上同窗按发现物类别补一句。
## ACC-M06-SERVICE-C10
func test_waitress_story_reply_and_category_reaction() -> void:
	for level: int in [1, 2]:
		var ctx: FlowContext = context()
		var site: DiscoveryState = ctx.state.discoveries[0]
		site.discovered = true
		site.excluded = false
		var npc: PubNpc = ctx.state.pub_npcs[0]
		npc.level = level
		ui.choices = [Choice.answer(site.id)]
		await PubWaitressFlow.stories(FacilityDialog.new(ctx), npc)
		var definition: DiscoveryDef = ctx.data.discovery(site.id)
		assert_eq(ui.texts[0].id, PubText.message(313).id)
		if level < 2:
			assert_eq(ui.texts.size(), 1)
			assert_eq(ui.appended.size(), 0)
		else:
			assert_eq(ui.appended.size(), 1, "313与反应句同窗")
			var reaction: int = PubWaitressFlow.STORY_REACTIONS[definition.category & 7]
			assert_eq(ui.texts[1].id, PubText.message(reaction).id)


## RC-075：中文2BC7C..2BCC5，没有礼物类物品时按+12 bit01说330或331。
## ACC-M06-SERVICE-C10
func test_waitress_gift_without_items_speaks_by_role() -> void:
	for role: int in [0, 1]:
		var ctx: FlowContext = context()
		ctx.state.party.item_ids.fill(-1)
		var npc: PubNpc = ctx.state.pub_npcs[0]
		npc.role = role
		await PubWaitressFlow.gifts(FacilityDialog.new(ctx), npc)
		assert_eq(ui.texts.size(), 1)
		assert_eq(ui.texts[0].id, PubText.message(330 if role == 1 else 331).id)


## RC-075：中文2C10D..2C125，好感不足委托调查时说533。
## ACC-M06-SERVICE-C10
func test_waitress_investigation_low_favor_speaks_533() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.investigation_target = -1
	npc.role = 0
	npc.favor = 79
	ctx.services.economy.hero().national_command_modifier = false
	await PubInvestigationFlow.run(ctx, npc.id)
	assert_eq(ui.texts.size(), 1)
	assert_eq(ui.texts[0].id, InvestigationText.message(533).id)
