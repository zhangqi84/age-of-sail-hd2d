# 验收：无（RC-175，主导 11-02：原版画错了人的台词，像章与名牌换成真正说话的人；立绘调用照原版不动）
# 王宫“好吧！给，拿去。”是国王说的（原版挂参谋）；收债的“可恶！让他跑了。”是主角说的（原版挂债务人）；
# 敌国港宣判没有立绘，名牌写“港口官员”、不出像章。下一句不在表里时回到原来的说话人。
extends UiWalkTest


## C4：逐句换人表在 content/story/speaker_overrides.json，经构建进数据目录，由核心 StageResolver 解析。
func test_recast_table() -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	var stage: StageResolver = StageResolver.new(StageTables.load_from(main.content_directory))
	var king: StageCue = stage.facility_line(
		state, DialogPortrait.Kind.FACE, 0, "dos-zh:MESSAGE.DAT:byte:0000637C"
	)
	assert_eq(king.dialog_kind, DialogPortrait.Kind.KING)
	var advisor: StageCue = stage.facility_line(
		state, DialogPortrait.Kind.FACE, 0, "ui:harbor.message", 28
	)
	assert_eq(advisor.dialog_kind, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST, "船长，金币用完了")
	var plain: StageCue = stage.facility_line(
		state, DialogPortrait.Kind.FACE, 0, "ui:harbor.message", 29
	)
	assert_eq(plain.source, StageCue.SOURCE_FACILITY, "不在表里：照原来的说话人")
	assert_eq(_title(stage, state, "dos-zh:MESSAGE.DAT:byte:00006035"), &"ui:dialog.port_official")
	assert_eq(
		_title(stage, state, "dos-zh:SNR3.MES:byte:00000850"),
		&"ui:dialog.palace_attendant",
		"国王正找您呢！快请进！"
	)
	assert_eq(
		_title(stage, state, "dos-zh:SNR6.MES:byte:000017A5"),
		&"ui:dialog.palace_guard",
		"这里不是你们这些人来的地方"
	)


static func _title(stage: StageResolver, state: GameState, key: String) -> StringName:
	var cue: StageCue = stage.facility_line(state, DialogPortrait.Kind.FACE, 0, key)
	if cue.kind != StageCue.Kind.TITLE or not cue.name is TextRef:
		return &""
	var ref: TextRef = cue.name
	return ref.id


## 王室任务的君主头像来自变量，说话人表里没有这些事件：按头像号认出君主，名牌不再空着。
func test_story_name_by_face_finds_monarch() -> void:
	if not ready_to_walk():
		return
	var king: Notable = null
	for notable: Notable in session.ctx.state.notables:
		if notable.id == DialogPortrait.king_notable(0):
			king = notable
	assert_not_null(king)
	var expected: String = main.ui.label(TextRef.of(StringName(king.name_text_id)))
	# C4：按头像认君主移到核心 StageResolver。
	var story: StoryService = session.ctx.services.story
	var cue: StageCue = story.stage.story_line(
		session.ctx.state, data, "", 1, king.portrait_id, "t:x"
	)
	assert_eq(main._cue_label(cue), expected)
	assert_ne(expected, "")


func test_recast_swaps_speaker_for_one_line() -> void:
	if not ready_to_walk():
		return
	var portraits: DialogPortraits = main.interaction.portraits
	var lower: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
	var state: GameState = session.ctx.state
	main.interaction.show_portrait(DialogPortrait.Kind.PERSON, _other(state), lower)
	var debtor: String = portraits.speaker_name()
	var hero: String = main._dialog_speaker_name(DialogPortrait.Kind.HERO, 0)
	assert_ne(debtor, hero)
	main.interaction._narrate(TextRef.of(&"dos-zh:MESSAGE.DAT:byte:00004409"))
	assert_eq(portraits.speaker_name(), hero, "收债“可恶！让他跑了。”挂主角")
	var key: StringName = main._dialog_portrait_key(DialogPortrait.Kind.HERO, state.player.hero_id)
	assert_eq(portraits.speaker_id(), key)
	main.interaction._narrate(TextRef.of(&"dos-zh:MESSAGE.DAT:byte:00006035"))
	assert_eq(portraits.speaker_name(), main.ui.label(TextRef.ui("dialog.port_official")))
	assert_eq(portraits.speaker_id(), &"", "港口官员没有立绘，不出像章")
	main.interaction._narrate(TextRef.ui("dialog.random_patron"))
	assert_eq(portraits.speaker_name(), debtor, "下一句回到原来的说话人")
	portraits.clear()


func _other(state: GameState) -> int:
	for person: Person in state.persons:
		if person.id != state.player.hero_id and person.portrait_selector >= 6:
			return person.id
	return state.player.hero_id


## 王宫侍从没有头像：设施里挂“侍从”名牌、不出像章，文字框正文不再空着像章的位置。
func test_attendant_in_facility_returns_text_clear() -> void:
	if not ready_to_walk():
		return
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"mouse")
	var port: int = data.id_of(&"original:port:0")
	session.ctx.state.world.current_port_id = port
	var seen: Array = []
	var policy: Callable = func(_w: UiWalker) -> Dictionary:
		if seen.is_empty():
			var view: FacilityView = main.ui.facility_view
			main.interaction.show_portrait(
				DialogPortrait.Kind.HERO, 0, DialogPortrait.Slot.LOWER_RIGHT
			)
			main.interaction._narrate(TextRef.of(&"dos-zh:SNR3.MES:byte:00000850"))
			seen.append_array(
				[view.nameplate.text, view.medallion.visible, main.text_box.left_clear]
			)
		return {"op": UiWalker.CANCEL}
	var task: Callable = func() -> void: await FacilityMenuFlow.run(session.ctx, &"pub", port)
	await walker.run(task, policy)
	var attendant: String = main.ui.label(TextRef.ui("dialog.palace_attendant"))
	assert_eq(seen, [attendant, false, 0.0], "侍从名牌、无像章、正文不让位")
	main.interaction.portraits.clear()
