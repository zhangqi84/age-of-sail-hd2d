# R6:DOS-CH:WAITRESS：入口一次10，子动作取消返回菜单，无日时钟。
class_name PubWaitressFlow
extends RefCounted

## 原版入口费：每次进女侍菜单收一次（R6:DOS-CH:WAITRESS）。
const ENTRY_FEE: int = 10
## A3 酒-12：送礼的道具格菜单 ID（ItemBagView 认它画实物卡）。
const GIFT_MENU: StringName = &"pub.waitress.gift"
## 中文2BB49..2BB6D：按发现物类别0..7的反应句（13Ah、13Bh、13Ch..140h、13Bh）。
const STORY_REACTIONS: Array[int] = [314, 315, 316, 317, 318, 319, 320, 315]


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	# 中文2C537：用进酒馆时定下的AEEE，不在这里重算。
	var npc: PubNpc = d.services.economy.pub_session(port_id).waitress
	if npc == null:
		return d.result(true)
	# 中文2C537（waitress-job-hint.md）：进门先由老板说 92h“{女侍}是我们这里最出名的酒吧女郎。请付１０枚金币。”，
	# 再收钱（不够说 93h）。主导 11-21：原版有现成台词就不用现代句替换，费用短讯与女侍问候照旧保留。
	var waitress: TextRef = TextRef.ui("facility.barmaid")
	if not npc.name_text_id.is_empty():
		waitress = TextRef.of(StringName(npc.name_text_id))
	await ctx.ui.show_text(PubText.message(146, [waitress]))
	if not d.valid():
		return d.result(true)
	if not d.services.economy.can_pay(ENTRY_FEE):
		# 契约 29（portrait-callsites.md 2C5E2）：会计说 93h“船长，金币不够了。”，2C5F6 关窗。
		DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
		await ctx.ui.show_text(PubText.message(147))
		DialogPortrait.close(ctx)
		return d.result(true)
	d.services.economy.add_money(-ENTRY_FEE, &"pub.waitress.entry")
	# RC-173 现代化改动（DEC-MODERNIZE）：收了多少另走左下短讯（A3 酒-10，主导 11-18），
	# 对白框留给女侍的问候。
	ctx.events.emit(&"economy.fee_paid", {"what": "waitress", "money": ENTRY_FEE})
	var hero: Person = d.services.economy.hero()
	while d.valid():
		# A3 酒-10（定稿帧 10）：菜单下对白框里女侍说一句（追加不等键，菜单作答后收起）；文案待线 3 定稿。
		DialogPortrait.show_waitress(ctx, npc)
		await ctx.ui.append_text(TextRef.ui("facility.say.pub.waitress_greet"))
		var options: Array[MenuOption] = []
		for action: int in actions(hero != null and hero.national_command_modifier):
			options.append(MenuOption.make(action, TextRef.ui("pub.waitress.action.%d" % action)))
		var choice: Choice = await d.choose(&"pub.waitress", options)
		if choice.cancelled:
			DialogPortrait.close(ctx)
			return d.result(true)
		# RC-075 / 中文2C628..2C67E：赠礼以外的动作先画女侍（7EAC），回来后关窗；赠礼自己画、自己关。
		if choice.value == 1:
			DialogPortrait.close(ctx)
		match choice.value:
			0:
				await stories(d, npc)
			1:
				await gifts(d, npc)
			2:
				var investigation: FlowResult = await d.services.fleet.run_pub_investigation(
					ctx, npc.id
				)
				if not d.valid() or investigation.kind == FlowResult.Kind.LOAD_REQUESTED:
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			3:
				var asked: FlowResult = await ask_info(d, npc, port_id)
				if not d.valid() or asked.kind == FlowResult.Kind.LOAD_REQUESTED:
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if choice.value != 1:
			DialogPortrait.close(ctx)
	return d.result()


## 中文2C552..2C59A（CITY-10）：主角+31 bit10置位时只列后两项（调查结果、探听情报），
## 行号仍映到原动作ID。该路径能否见到女侍由进酒馆时的旧AEEE决定（PubWaitressRules.at_entry）。
static func actions(special: bool) -> Array[int]:
	var result: Array[int] = [0, 1, 2, 3]
	if special:
		result = [2, 3]
	return result


## 中文消费域原版只取0..89；扩展集合按内容所有者加入，不截扩展ID。
static func story_candidates(ctx: FlowContext) -> Array[int]:
	var result: Array[int] = []
	for site: DiscoveryState in ctx.state.discoveries:
		var key: String = String(ctx.data.key_of(&"discoveries", site.id))
		if key.begins_with("original:discovery:") and key.get_slice(":", 2).to_int() >= 90:
			continue
		if site.discovered and not site.excluded:
			result.append(site.id)
	return result


static func stories(d: FacilityDialog, npc: PubNpc) -> void:
	var options: Array[MenuOption] = []
	for identifier: int in story_candidates(d.ctx):
		options.append(MenuOption.make(identifier, WorldText.discovery(d.ctx, identifier)))
	if options.is_empty():
		# 中文2BBB0..2BBC3：没有可讲的见闻说138h「嘿，別空說瞎話……」。
		await d.ctx.ui.show_text(PubText.message(312))
		return
	var choice: Choice = await d.choose(&"pub.waitress.story", options)
	if choice.cancelled or not story_candidates(d.ctx).has(choice.value):
		return
	var definition: DiscoveryDef = d.ctx.data.discovery(choice.value)
	if definition == null:
		Diagnostics.warn(&"pub.waitress_discovery_missing", {"id": choice.value})
		return
	# RC-075 / 中文2BBE6（2e09:681C = 39AAC）：先弹所讲发现物的卡片并等键，再说139h。
	await d.ctx.ui.choose(WorldText.discovery_card(d.ctx, choice.value, &"pub.waitress.discovery"))
	if not d.valid():
		return
	# 中文2BC03..2BC2E：先说139h；好感二级以上同窗再按发现物类别（+6&7）补一句，一次等键。
	if npc.level >= 2:
		await d.ctx.ui.append_text(PubText.message(313))
		await d.ctx.ui.show_text(PubText.message(STORY_REACTIONS[definition.category & 7]))
	else:
		await d.ctx.ui.show_text(PubText.message(313))
	if not d.valid():
		return
	PubWaitressRules.story(d.state, npc, definition.difficulty)


static func gifts(d: FacilityDialog, npc: PubNpc) -> void:
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while d.valid():
		var spec: ItemMenuSpec = gift_menu(d)
		if spec.options.is_empty():
			# 中文2BC7C..2BCC5：没有礼物类物品，先画女侍（2BCA1），按女侍+12 bit01说14Ah或14Bh，2BDD1关窗。
			DialogPortrait.show_waitress(d.ctx, npc)
			await d.ctx.ui.show_text(PubText.message(330 if npc.role & 1 else 331))
			DialogPortrait.close(d.ctx)
			return
		var choice: Choice = await cursor.choose(d.ctx, spec)
		if not d.valid() or choice.cancelled:
			return
		var definition: ItemDef = d.ctx.data.item(choice.value)
		if definition == null:
			Diagnostics.warn(&"pub.waitress_item_missing", {"id": choice.value})
			continue
		if definition.category not in [10, 11]:
			continue
		var item: ItemState = d.services.economy.item_state(choice.value)
		var slot: int = d.state.party.item_ids.find(choice.value)
		if item == null or slot < 0:
			continue
		# A3 酒-12（分镜 4.7）：确认卡“将{道具}送给她吗？”（羊皮纸问句卡）。
		var question: TextRef = TextRef.ui("pub.waitress.gift_confirm", [definition.name])
		var confirmed: Choice = await d.ctx.ui.confirm(question, ConfirmCardSpec.question(question))
		if not d.valid():
			return
		if confirmed.cancelled or confirmed.value != 1:
			continue
		# 中文2BD14：确认送出后画女侍，送完在2BDD1关窗。
		DialogPortrait.show_waitress(d.ctx, npc)
		var bonus: int = PubWaitressRules.gift_bonus(
			npc.level, definition.category, item.rating_or_discovery
		)
		var old: int = npc.favor
		npc.favor = mini(100, old + bonus)
		d.state.party.item_ids[slot] = -1
		# 中文2BD79..2BD8F：双倍且旧好感>=80才输出325，不另加奖励。
		if bonus > mini(item.rating_or_discovery, 10) and old >= 80:
			await d.ctx.ui.show_text(PubText.message(325))
		DialogPortrait.close(d.ctx)
		return


## A3 酒-12（分镜 4.7）：只列礼物类（类别 10、11），港内 HD 画成随身物同款实物小卡＋右侧大卡
## （ItemBagView），没有界面切图回落到通用列表时是表格。选择值保留道具 ID，重复道具各占一行（显示层按 ID 合并）。
static func gift_menu(d: FacilityDialog) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = GIFT_MENU
	spec.title = TextRef.ui("pub.waitress.action.1")
	spec.columns = [TextRef.ui("item.name"), TextRef.ui("item.category")]
	# bag_items只返回已登记ID；这里须保留对损坏/扩展缺定义袋槽的诊断。
	for identifier: int in d.state.party.item_ids:
		if identifier == -1:
			continue
		var definition: ItemDef = d.ctx.data.item(identifier)
		if definition == null:
			Diagnostics.warn(&"pub.waitress_item_missing", {"id": identifier})
			continue
		if definition.category not in [10, 11]:
			continue
		spec.options.append(MenuOption.make(identifier, definition.name))
		spec.cells.append([definition.name, ItemUseRules.category_text(definition.category)])
		(
			spec
			. row_metadata
			. append(
				{
					"item_id": identifier,
					"category": definition.category,
					"image_selector": definition.image_selector,
					"desc_key": "item.desc." + definition.key,
					"desc": ItemUseFlow.original_description(definition.key),
				}
			)
		)
	return spec


## 中文2C4C5（2fd9:7535）：先显示0x18E，再循环话题菜单直到取消；第一项需D5E、D5F都非零。
static func ask_info(d: FacilityDialog, npc: PubNpc, port_id: int) -> FlowResult:
	var options: Array[MenuOption] = [
		MenuOption.make(
			0,
			TextRef.ui("pub.waitress.topic.0"),
			(
				IntOps.u8(d.state.story.public_phase) != 0
				and IntOps.u8(d.state.story.public_phase >> 8) != 0
			)
		),
		MenuOption.make(1, TextRef.ui("pub.waitress.topic.1")),
		MenuOption.make(2, TextRef.ui("pub.waitress.topic.2"))
	]
	while d.valid():
		var choice: Choice = await d.choose(&"pub.waitress.topic", options)
		if choice.cancelled:
			return d.result(true)
		match choice.value:
			0:
				if not options[0].enabled:
					continue
				var hint: FlowResult = await PubWaitressJobHintFlow.run(d, npc, port_id)
				if hint.kind == FlowResult.Kind.LOAD_REQUESTED:
					return hint
			1:
				var code: int = PubWaitressRules.chat(
					npc, d.ctx.rng.main.roll(50, &"pub.waitress.chat")
				)
				await d.ctx.ui.show_text(PubText.message(code))
			2:
				# 404“我今年{0:d}岁”带女侍年龄（PubNpc.age，每年由 PubAgingRules 加一）；403 不带参数。
				await d.ctx.ui.show_text(
					PubText.message(404, [npc.age]) if npc.favor > 80 else PubText.message(403)
				)
	return d.result()
