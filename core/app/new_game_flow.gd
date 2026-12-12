# K13 AP-3：中文1B764/1B7F8/1B815/1B82E；拒绝只恢复姓名。
class_name NewGameFlow
extends RefCounted
const NAME_CHARACTER_LIMIT: int = 6
## 姓名输入的“返回上一步”（cancelled 为真）；与原版取消2区分。
const BACK: int = 4


static func run(session: GameSession) -> FlowResult:
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	var heroes: Array[Dictionary] = session.data.selectable_heroes()
	while ctx.state == owner:
		var menu: MenuSpec = MenuSpec.make(&"app.heroes")
		for ordinal: int in heroes.size():
			var text_id: String = heroes[ordinal]["text_id"]
			menu.options.append(MenuOption.make(ordinal, TextRef.of(StringName(text_id))))
		var choice: Choice = await ctx.ui.choose(menu)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if choice.cancelled:
			return FlowResult.make()
		if choice.value < 0 or choice.value >= heroes.size():
			continue
		# 中文1B7F8先身份再确认；拒绝不回滚、不重新装模板。
		var hero_id: int = heroes[choice.value]["id"]
		owner.player.hero_id = hero_id
		owner.meta.hero = hero_id
		var hero: Person = owner.person(hero_id)
		if hero == null or owner.player_fleet() == null:
			Diagnostics.error(&"app.new_game.hero_binding")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var accepted: Choice = await ctx.ui.confirm(TextRef.ui("new_game.hero_confirm"))
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if accepted.value == 0:
			continue
		var first: String = hero.custom_first_name
		var last: String = hero.custom_last_name
		# 新游戏引导（docs/architecture/new-game-flow.md，用户10-24确认）：输入框预填当前名字；
		# “返回”（cancelled且value为BACK）在名回到选主角、在姓回到名，规则写回语义不变。
		var part: int = 0
		while part < 2:
			# 中文35CC8两次AL6；35935按双字节字符槽计数，每段12B+NUL。
			var answer: Choice = await ctx.ui.input_name(
				TextRef.ui("new_game.name.%d" % part), NAME_CHARACTER_LIMIT, _current(hero, part)
			)
			if ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if answer.cancelled and answer.value == BACK:
				part -= 1
				if part < 0:
					break
				continue
			# 中文35935：取消2、空提交3均不覆盖；非空提交1才复制本字段。
			if (
				not answer.cancelled
				and not answer.text.is_empty()
				and answer.text.length() <= NAME_CHARACTER_LIMIT
			):
				ctx.services.fleet.set_new_game_names(
					answer.text if part == 0 else hero.custom_first_name,
					answer.text if part == 1 else hero.custom_last_name
				)
			part += 1
		if part < 0:
			ctx.services.fleet.set_new_game_names(first, last)
			continue
		accepted = await ctx.ui.confirm(TextRef.ui("new_game.name_confirm"))
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if accepted.value == 0:
			ctx.services.fleet.set_new_game_names(first, last)
			continue
		return commit(session)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 预填值：已改过的用改后的，否则用原版姓名文本。
static func _current(hero: Person, part: int) -> TextRef:
	var custom: String = hero.custom_first_name if part == 0 else hero.custom_last_name
	if not custom.is_empty():
		return TextRef.ui("name.value", [custom])
	var text_id: String = hero.first_name_text_id if part == 0 else hero.last_name_text_id
	return TextRef.of(StringName(text_id)) if not text_id.is_empty() else null


static func commit(session: GameSession) -> FlowResult:
	var ctx: FlowContext = session.ctx
	var world: WorldService = ctx.services.world
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	ctx.state.player.custom_name = hero.custom_name
	# 中文1BB49十步：实体查询代替C2CE/C2D4原指针，不另建DOS内存。
	world.initialize_player_fleet_status()
	ctx.services.fleet.initialize_new_game_luck(ctx.rng.main)
	ctx.state.world.current_port_id = ctx.state.player_fleet().home_port_id
	world.mark_new_game_port(ctx.state.world.current_port_id)
	if not world.initialize_new_game_discoveries(ctx):
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	world.initialize_new_game_origin()
	ctx.services.calendar.on_new_game_resume()
	world.initialize_new_game_chart()
	# #321 中文1BB90..1BBA5：附属768字节航海日志全填FF，即清空。
	world.initialize_new_game_voyage_log()
	# 新状态发布必须重建Services；保留原设置与已消耗随机，不重新初始化。
	if not session.adopt(ctx.state):
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	(session.ctx.services.world as WorldService).initialize_new_game_origin()
	session.restart_elapsed()
	session.games_started += 1
	return FlowResult.make(FlowResult.Kind.OK, 1)
