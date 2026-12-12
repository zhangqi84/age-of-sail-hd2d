# 验收：无（ART-12 契约 29 立绘画面截图，不由 GUT 自动执行；带窗口运行，实际画面仍需主导与用户验收）。
# 用真实组合根 main.tscn（GameInteraction、DialogPortraits、文字框、设施视图、海上视图）跑生产流程，
# 停在文字或菜单处截图：酒馆请客（随机脸）、酒馆见面（对方在场的子菜单）、王宫形势（国王）、
# 海上交涉（对方提督），以及左上、右下同时显示的版式演示（直接调 UiPort.show_portrait）。
# 用法：godot --path . -s res://tests/visual/capture_dialog_portraits.gd -- <输出目录> <数据目录> [尺寸,…]
extends SceneTree

var output: String = ""
var main: GameMain
var session: GameSession
var data: GameData
var sizes: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720)]
var shots: Array[String] = []


func _initialize() -> void:
	create_timer(240.0, true, false, true).timeout.connect(func() -> void: ToolQuit.quit(self, 3))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("portrait-shots")
	if args.size() > 2:
		sizes.clear()
		for part: String in args[2].split(","):
			sizes.append(Vector2i(part.get_slice("x", 0).to_int(), part.get_slice("x", 1).to_int()))
	DirAccess.make_dir_recursive_absolute(output)
	run.call_deferred()


func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	if args.size() > 1:
		main.content_directory = args[1]
	data = GameData.load_from(main.content_directory)
	main.injected_data = data
	# 让生产启动流程停在标题，不进入真正的游戏流程；截图用下面自建的会话。
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(message: String) -> void: push_error(message)
	)
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	session = GameSession.new(data, main.interaction, EventBus.new())
	session.adopt(GameState.new_game(data, 0))
	# RC-140：若昂开局现金为 0，请客上限是 0 瓶；下面直接提交 5 瓶会绕过输入上限扣成负数。
	# 先给足够的钱，让请客走正常可付的路径。
	session.ctx.state.player.money = 10000
	main.session = session
	main.presentation.attach_session(session)
	for size: Vector2i in sizes:
		DisplayServer.window_set_size(size)
		var suffix: String = "_%dx%d" % [size.x, size.y]
		enter_port()
		await pub_treat("pub_treat" + suffix)
		await pub_meet("pub_meet" + suffix)
		await two_slots("two_slots" + suffix)
		await palace_power("palace_power" + suffix)
		await sea_negotiate("sea_negotiate" + suffix)
	print("PORTRAIT_SHOTS ", JSON.stringify(shots))
	ToolQuit.quit(self, 0)


func lisbon() -> int:
	return data.id_of(&"original:port:0")


func enter_port() -> void:
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(lisbon()), lisbon())
	CityActorFlow.initialize(session.ctx, city._walk)
	session.ctx.state.world.current_port_id = lisbon()
	main.switch_stage(GameFlow.Phase.PORT)


func open_facility(kind: StringName) -> void:
	var economy: EconomyService = session.ctx.services.economy
	economy.begin_facility(kind, lisbon())
	main.presentation.present_facility(economy.active_facility())


func close_facility() -> void:
	session.ctx.services.economy.end_facility()
	main.presentation.present_facility(null)


## 等文字打完、菜单出现。
func settle() -> void:
	for frame: int in 10:
		await process_frame
	if main.text_box.active:
		main.text_box.tick(30.0)
	for frame: int in 20:
		await process_frame


func capture(name: String) -> void:
	await settle()
	var image: Image = root.get_texture().get_image()
	var path: String = output.path_join(name + ".png")
	if image != null and image.save_png(path) == OK:
		shots.append(name)
		var portraits: DialogPortraits = main.interaction.portraits
		print(
			(
				"SHOT %s size=%s lower=%s upper=%s"
				% [
					name,
					image.get_size(),
					portraits.is_showing(DialogPortrait.Slot.LOWER_RIGHT),
					portraits.is_showing(DialogPortrait.Slot.UPPER_LEFT)
				]
			)
		)


## 把正在等待的对话一路确认或取消，直到流程结束。
func drain(done: Array[bool]) -> void:
	for step: int in 60:
		if done[0]:
			return
		if main.text_box.active:
			main.text_box.tick(30.0)
			main.text_box.advance()
		elif main.ui.active:
			main.ui.cancel()
		await process_frame


## 2AFF1：扣款后右下随机脸，印 24h。
func pub_treat(name: String) -> void:
	open_facility(&"pub")
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await PubTreatFlow.run(session.ctx, lisbon())
		done[0] = true
	task.call()
	await settle()
	main.ui.submit(Choice.answer(5))
	await capture(name)
	await drain(done)
	close_facility()


## 2BB1E：选人后对方画在右下，子菜单期间一直在场（PubMeetFlow.run 选人后的同一调用）。
func pub_meet(name: String) -> void:
	open_facility(&"pub")
	var person_id: int = guest()
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		DialogPortrait.show_person(session.ctx, person_id)
		await PubMeetFlow.person_menu(session.ctx, lisbon(), person_id)
		DialogPortrait.close(session.ctx)
		done[0] = true
	task.call()
	await capture(name)
	await drain(done)
	close_facility()


## 版式演示：左上主角、右下对方同时显示（原版 2B95B 交谈时的位置关系）。
func two_slots(name: String) -> void:
	open_facility(&"pub")
	var done: Array[bool] = [false]
	var ctx: FlowContext = session.ctx
	var task: Callable = func() -> void:
		DialogPortrait.show_person(ctx, guest())
		ctx.ui.show_portrait(DialogPortrait.Kind.HERO, -1, DialogPortrait.Slot.UPPER_LEFT)
		# 30h（48）“哈啰，下次跟我们一起出海吧！”：主角在左上说。
		await ctx.ui.show_text(TextRef.of(&"dos-zh:MESSAGE.DAT:byte:00000B9D"))
		DialogPortrait.close(ctx, DialogPortrait.Slot.UPPER_LEFT)
		DialogPortrait.close(ctx)
		done[0] = true
	task.call()
	await capture(name)
	await drain(done)
	close_facility()


## 2F419：王宫形势由 7E60 国王窗讲。
func palace_power(name: String) -> void:
	open_facility(&"palace")
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await PalaceGrantFlow.run(session.ctx, lisbon())
		done[0] = true
	task.call()
	await settle()
	main.ui.submit(Choice.answer(0))
	await capture(name)
	await drain(done)
	close_facility()


## 25384/253C7：海上交涉，对方提督画在右下。
func sea_negotiate(name: String) -> void:
	var state: GameState = session.ctx.state
	var player: Fleet = state.player_fleet()
	var port: PortDef = data.port(lisbon())
	state.world.current_port_id = -1
	player.world_x = port.world_x
	player.world_y = port.world_y
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
	main.switch_stage(GameFlow.Phase.SEA)
	var target: Fleet = null
	for fleet: Fleet in state.fleets:
		var admiral: Person = state.person(fleet.admiral_id)
		if admiral != null and fleet != player and has_face(admiral):
			target = fleet
			break
	if target == null:
		push_warning("没有带立绘的提督舰队")
		return
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await SeaNegotiateFlow.talk(session.ctx, target)
		done[0] = true
	task.call()
	await capture(name)
	await drain(done)


## 酒馆客人：取第一位固定头像且已有立绘、不在主角舰队的人物。
func guest() -> int:
	var state: GameState = session.ctx.state
	for person: Person in state.persons:
		if person.id != state.player.hero_id and not state.party.person_ids.has(person.id):
			if has_face(person):
				return person.id
	return -1


func has_face(person: Person) -> bool:
	var art: ArtResolver = ArtResolver.new(main.content_directory)
	return art.resolve(PortraitIds.person(person, 0), &"shared") != null
