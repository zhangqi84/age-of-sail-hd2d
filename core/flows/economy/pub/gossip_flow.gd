# 中文2B6A0..2B7BC：Pub/Lodge唯一普通传闻，任务截取先于固定R8/R4。
class_name PubGossipFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int, person_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	if d.services.story != null and TaskNativeFlow.matches(ctx, person_id):
		return await TaskNativeFlow.action(ctx, person_id)
	var current: int = TaskNativeFlow.original_port(ctx, port_id)
	if current < 0:
		Diagnostics.warn(&"pub.gossip_port_domain_missing", {"port": port_id})
		return d.result()
	var target: int = mini(99, current + ctx.rng.main.roll(8, &"pub.gossip.forward"))
	target -= mini(ctx.rng.main.roll(4, &"pub.gossip.backward"), target)
	var target_id: int = TaskNativeFlow.original(ctx, "port", target)
	if target == current:
		var drink: Dictionary = ctx.data.pub_drink(ctx.state.port(port_id).drink_selector)
		if drink.is_empty():
			return d.result()  # getter已诊断缺饮品表；不解引用空记录或制造替代名称。
		var drink_name: String = drink["name_text_id"]
		await ctx.ui.show_text(PubText.message(47, [TextRef.of(StringName(drink_name))]))
	else:
		var person: Person
		# GameData.ids按ID升序，包括扩展人物；不叠加酒馆可见性过滤。
		for identifier: int in ctx.data.ids(&"persons"):
			var candidate: Person = ctx.state.person(identifier)
			if (
				candidate != null
				and candidate.port_id == target_id
				and candidate.fleet_interaction_eligible
			):
				person = candidate
				break
		var args: Array = [TaskUi.port(ctx, target_id)]
		if person != null:
			args.append(TextRef.of(StringName(person.last_name_text_id)))
		await ctx.ui.show_text(PubText.message(571 if person == null else 570, args))
	return d.result()
