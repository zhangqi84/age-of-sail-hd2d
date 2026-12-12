# 验收：无（RC-129 第 1 项：回想重看“离家”时公爵夫人那句主角名为空；真实内容开新游戏跑离家入口）
# 新游戏走的分支不经过母亲那句，重看按描述逐拍播放，解锁时要按主角补上姓名参数。
extends UiWalkTest

const ENTRY: String = "dos-zh:SNR1.DAT:event:00000032"
const KEY: String = "SNR1:00000032"
const T_MOTHER: String = "dos-zh:SNR1.MES:byte:00001294"


func _entry(service: StoryService) -> Array:
	for descriptor: Dictionary in service.scripts:
		var script: Dictionary = descriptor["script"]
		var entries: Array = script["entries"]
		for entry: Dictionary in entries:
			if str(entry.get("id", "")) == ENTRY:
				return [script, entry]
	return []


func test_leave_home_records_args_of_first_line() -> void:
	if not ready_to_walk():
		return
	var store: StoryGalleryStore = StoryGalleryStore.new(MemorySaveBackend.new())
	main.story.gallery = store
	var ctx: FlowContext = session.ctx
	# 走查底座的会话没带内容目录，剧情目录在这里按生产同一方式装入。
	var service: StoryService = StoryCatalog.load_from(OS.get_environment("NEWKOUKAI2_DATA"), data)
	assert_not_null(service, "剧情目录装入")
	if service == null:
		return
	service.bind_state(ctx.state)
	# 生产会话的剧情服务就是这份目录（main 的回想补参从 session.ctx.services.story 取文本表）。
	ctx.services.story = service
	var found: Array = _entry(service)
	assert_eq(found.size(), 2, "找到离家入口")
	if found.size() != 2:
		return
	var script: Dictionary = found[0]
	var entry: Dictionary = found[1]
	var done: Array = []
	var run: Callable = func() -> void: done.append(await service.runner.run(ctx, script, entry))
	run.call()
	for frame: int in 3000:
		if not done.is_empty():
			break
		await get_tree().process_frame
		if main.text_box.active:
			main.text_box.tick(10.0)
			main.text_box.advance()
		elif main.ui.active and main.ui.is_menu_ready():
			main.ui.submit(Choice.answer(0))
	gut.p("timeline %s" % [main.story.timeline])
	gut.p("unlocked %s" % [store.unlocked()])
	var args: Array = store.args_for(KEY, T_MOTHER)
	gut.p("mother args %s" % [args])
	assert_false(done.is_empty(), "离家入口跑完")
	assert_eq(args.size(), 2, "公爵夫人那句补上了姓、名两个参数（这次分支没经过）")
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	var plain: String = main.ui.text_service.plain(TextRef.of(StringName(T_MOTHER), args))
	var first: String = main.ui.label(TextRef.of(StringName(hero.first_name_text_id)))
	assert_true(plain.contains(first), "重看这句写出主角名：%s" % plain)
	assert_false(plain.contains("，，"), "不再出现“哎呀，，”")
