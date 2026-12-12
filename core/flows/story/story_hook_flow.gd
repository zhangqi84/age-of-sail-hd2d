# #75 / MOD10:EFFECTIVE:R05、MOD09 sea：A0/A1/A2不走建筑公共V63拦截。
class_name StoryHookFlow
extends RefCounted


static func run(
	ctx: FlowContext, service: StoryService, kind: String, scopes: Array[String]
) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var result: FlowResult = FlowResult.make()
	var public_matched: bool = false
	if service.scripts.is_empty():
		service._warn_once(&"story.catalog_unwired")
	for scope: String in scopes:
		var bank: StoryVars = StoryVars.new(owner.story, scope)
		bank.enter()
		var trigger: Dictionary = _trigger(ctx, kind, bank)
		if trigger.is_empty():
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var phase: int = (
			owner.story.public_phase if scope == "public" else owner.story.personal_phase
		)
		for descriptor: Dictionary in service.scripts:
			if descriptor["pack"] != "original" or not _hero_matches(ctx, descriptor, scope):
				continue
			var script: Dictionary = descriptor["script"]
			var entries: Array = script["entries"]
			var selected: Dictionary = EntrySelector.select(
				entries, scope, phase & 255, phase >> 8, trigger, owner.settings.enabled_option_6
			)
			if not selected.is_empty():
				if scope == "public":
					public_matched = true
				service._seed(ctx, scope)
				service.runner.current_port = -1
				result = await service.runner.run(ctx, script, selected)
				if ctx.state != owner or ctx.services != services:
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
				if result.kind != FlowResult.Kind.OK:
					return result
			# 原版目录每bank/主角只有一份脚本；扩展脚本另走后置分派。
			break
		# A1任一路局部F8即结果8；A2的局部F8不能阻止另一个bank。
		var normal: bool = result.data.get("normal_return", true)
		if kind == "battle_before" and not normal:
			return result
	# 原版全部钩子后处理扩展；独立bank与ext随机，不能抢占原版首匹配。
	for descriptor: Dictionary in service.scripts:
		var pack: String = descriptor["pack"]
		if pack == "original":
			continue
		for scope: String in scopes:
			if not _hero_matches(ctx, descriptor, scope, false):
				continue
			var bank: StoryVars = StoryVars.new(owner.story, pack + ":" + scope)
			var phase: int = bank.read("__phase")
			var trigger: Dictionary = _trigger(ctx, kind, StoryVars.new(owner.story, scope))
			if trigger.is_empty():
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			var script: Dictionary = descriptor["script"]
			var entries: Array = script["entries"]
			var selected: Dictionary = EntrySelector.select(
				entries, scope, phase & 255, phase >> 8, trigger, true, false
			)
			if selected.is_empty():
				continue
			service.runner.current_port = -1
			var extended: FlowResult = await service.runner.run(
				ctx, script, selected, pack + ":" + scope
			)
			if ctx.state != owner or ctx.services != services:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if extended.kind != FlowResult.Kind.OK:
				return extended
	var personal: Variant = StoryVars.new(owner.story, "personal").read("v63")
	var shared: Variant = StoryVars.new(owner.story, "public").read("v63")
	result.data["skip_dialogue"] = personal != 0 or shared != 0
	result.data["public_matched"] = public_matched
	return result


static func _hero_matches(
	ctx: FlowContext, descriptor: Dictionary, scope: String, original: bool = true
) -> bool:
	var hero: int = descriptor["hero_id"]
	if not original:
		return hero < 0 or hero == ctx.state.player.hero_id
	return hero == -1 if scope == "public" else hero == ctx.state.player.hero_id


static func _trigger(ctx: FlowContext, kind: String, bank: StoryVars) -> Dictionary:
	if kind == "sea_day":
		return {
			"kind": kind, "params": {"voyage_day_low_byte": IntOps.u8(ctx.state.party.days_at_sea)}
		}
	var selector: Variant = bank.read("v60")
	if not selector is int:
		Diagnostics.warn(&"story.battle_selector_not_numeric")
		return {}
	var numeric: int = selector
	return {"kind": kind, "params": {"opponent_context": IntOps.u8(numeric)}}
