# #317 中文25CDE/25B33：港内MENU28第5项酬金设定。忠诚≥80婉拒；新薪低于现薪重输；
# 成交后忠诚按加薪额上调、槽薪写新薪/10。不抽随机、不推进时间。
class_name WageSetFlow
extends RefCounted

const MESSAGES: Dictionary = {
	220: "dos-zh:MESSAGE.DAT:byte:00001E4D",
	221: "dos-zh:MESSAGE.DAT:byte:00001E66",
	222: "dos-zh:MESSAGE.DAT:byte:00001E7B",
	223: "dos-zh:MESSAGE.DAT:byte:00001E8E",
	224: "dos-zh:MESSAGE.DAT:byte:00001E95",
}
const TITLE_OFFSET: int = 0x43b
const MAX_WAGE: int = 2000
const CONTENT_LOYALTY: int = 80


## side 为刚作答的指令子菜单（A3 ⑩ 定稿帧 20 面板标题取其中“酬金设定”一项）；只用于展示。
static func run(ctx: FlowContext, side: MenuSpec = null) -> FlowResult:
	var owner: GameState = ctx.state
	var fleet: FleetService = ctx.services.fleet
	while ctx.state == owner:
		var options: Array[MenuOption] = []
		var rows: Array[Dictionary] = []
		for person: Person in fleet.list_crew_members():
			options.append(
				MenuOption.make(person.id, TextRef.of(StringName(person.first_name_text_id)))
			)
			rows.append(row(owner, person))
		if options.is_empty():
			return FlowResult.make()
		var menu: FleetPanelSpec = FleetPanelSpec.make_panel(
			&"city.sidebar.wage.person", options, FleetPanelSpec.WAGE, rows
		)
		menu.title = InformationText.menu(TITLE_OFFSET)
		if side != null:
			menu.section = side.title
			for option: MenuOption in side.options:
				if option.value == 5:
					menu.heading = option.label
		var answer: Choice = await ctx.ui.choose(menu)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled:
			return FlowResult.make()
		await negotiate(ctx, answer.value)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## A3 ⑩ 定稿帧 20：一行的展示字段（只读）——人物（头像）、全名、职务、现薪（金币）。
static func row(state: GameState, person: Person) -> Dictionary:
	var slot: int = maxi(0, state.party.person_ids.find(person.id))
	var result: Dictionary = {
		"person": person,
		"name": InformationText.person_name(person),
		"wage": current_wage(state, slot),
	}
	if (
		person.post
		in [
			Person.Post.CAPTAIN,
			Person.Post.FIRST_MATE,
			Person.Post.ACCOUNTANT,
			Person.Post.CHIEF_NAVIGATOR,
		]
	):
		result["post"] = PostAssignFlow.post_name(person.post)
	return result


## 名册槽的现薪（槽里存的是薪/10）。
static func current_wage(state: GameState, slot: int) -> int:
	return IntOps.u8(state.party.wages_tens[slot]) * 10


static func negotiate(ctx: FlowContext, person_id: int) -> void:
	var owner: GameState = ctx.state
	var person: Person = owner.person(person_id)
	if person == null:
		return
	# 25B44..25B60：名册中找槽号，找不到用槽0。
	var slot: int = maxi(0, owner.party.person_ids.find(person_id))
	if person.loyalty >= CONTENT_LOYALTY:
		# 契约 29（portrait-callsites.md 25B76）：亮此人头像说 220，25B8A 关窗。
		DialogPortrait.show_person(ctx, person_id)
		await ctx.ui.show_text(message(220))
		DialogPortrait.close(ctx)
		return
	var current: int = current_wage(owner, slot)
	# 契约 29（25B9F）：参谋（会计优先）问薪，留到输入结束（25BF4 关窗）。
	DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
	if WageRules.speaker(owner) == person_id:
		await ctx.ui.append_text(message(221))
	else:
		await ctx.ui.append_text(message(222, [InformationText.person_first(person)]))
	var amount: int = 0
	while true:
		# RC-064：初值预填现薪；框可填原版 0..2000，低于现薪照原版被拒，所以原版范围写“（现薪～2000）”
		# （DS:A9BA，MAIN.EXE 47D0A）。#698：提示前加“某某的酬金：现薪 N 枚金币”，看得出给谁、预填的是现薪；
		# 范围由排版键给出，两端按 10-26 显示规则带千分位。
		var prompt: TextRef = TextRef.ui(
			"wage.prompt", [InformationText.person_first(person), current, MAX_WAGE]
		)
		var answer: Choice = await ctx.ui.input_number(prompt, 0, MAX_WAGE, 0, current)
		DialogPortrait.close(ctx)
		if ctx.state != owner or answer.cancelled:
			return
		amount = answer.value
		if amount >= current:
			break
		# 契约 29（25BFC）：此人嫌少，25C25 关窗。
		DialogPortrait.show_person(ctx, person_id)
		await ctx.ui.show_text(message(224))
		DialogPortrait.close(ctx)
		if ctx.state != owner:
			return
	await ctx.ui.show_text(message(223))
	if ctx.state != owner:
		return
	var loyalty: int = WageRules.raised_loyalty(person.loyalty, current, amount)
	ctx.services.fleet.set_wage(person_id, slot, IntOps.div_trunc(amount, 10), loyalty)


static func message(code: int, args: Array = []) -> TextRef:
	var identifier: String = MESSAGES[code]
	return TextRef.of(StringName(identifier), args)
