# 中文2AE01：请客公共提示只读，不借用会写任务的TaskNativeFlow.action。
class_name PubTreatHintFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var result: FlowResult = FlowResult.make()
	result.data["handled"] = false
	if IntOps.u8(ctx.state.story.public_phase) == 0:
		return result
	var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
	var mode: int = TaskRules.number(bank, 6)
	var target: int = IntOps.u8(TaskRules.number(bank, 17))
	if mode != 5 and not (mode == 11 and target != 255):
		return result
	var item: int = IntOps.u8(TaskRules.number(bank, 18))
	if mode == 11:
		for identifier: int in ctx.state.party.item_ids:
			if identifier < 0:
				continue
			var key: String = String(ctx.data.key_of(&"items", identifier))
			if key.begins_with("original:item:"):
				var ordinal: int = key.get_slice(":", 2).to_int()
				if ordinal == item or IntOps.u8(ordinal - item) == 0xf6:
					return result
	var port: int = TaskNativeFlow.original_port(ctx, port_id)
	if port < 0 or target % 3 != port % 3:
		return result
	var person: Person = ctx.state.person(TaskNativeFlow.original(ctx, "person", target))
	if person == null:
		Diagnostics.warn(&"pub.treat_target_missing", {"target": target})
		return result
	var d: FacilityDialog = FacilityDialog.new(ctx)
	result.data["handled"] = true
	var surname: TextRef = TextRef.of(StringName(person.last_name_text_id))
	if person.port_id >= 0 and person.port_id != 255:
		var name: TextRef = TaskUi.port(ctx, person.port_id)
		# 中文2fd9:5f2a..5f3e：600 后同框追加港口经纬度（2A5B4，只读），再接 601。
		var location: TextRef = PubText.message(600, [name])
		var reading: TextRef = ItemUseFlow.port_reading(ctx, person.port_id)
		if reading != null:
			location = ItemUseRules.concat(location, reading)
		for ref: TextRef in [PubText.message(599, [person.first_name, surname, name]), location]:
			await ctx.ui.show_text(ref)
			if not d.valid():
				return d.result()
		await ctx.ui.show_text(PubText.message(601))
	else:
		var nation: int = IntOps.div_trunc(person.raw_fleet_index, 10)
		var suffix: int = person.raw_fleet_index % 10
		var category: int = 0 if suffix == 0 else 1 if suffix < 5 else 2
		if nation >= CombatText.NATION_OFFSETS.size():
			Diagnostics.warn(&"pub.treat_fleet_domain_missing", {"person": person.id})
			return result
		await ctx.ui.show_text(
			PubText.message(
				602,
				[
					person.first_name,
					surname,
					TextRef.of(
						StringName("dos-zh:MAIN.EXE:byte:%08X" % CombatText.NATION_OFFSETS[nation])
					),
					TextRef.of(PubText.FLEET_CLASSES[category])
				]
			)
		)
		if not d.valid():
			return d.result()
		await ctx.ui.show_text(PubText.message(603))
	if not d.valid():
		return d.result()
	return result
