# 验收：无（RC-044：剧情对话只出主角立绘；用户 10-30 选 B：只站当前说话人、固定在左、换人时立绘跟着换）
# HD 皮肤下三人对话（母亲 19、若昂 0、阿尔伯特 33，开局 SNR1）：左侧单人位只站当前窗口的说话人，
# 三个站位不显示；同一人连着说话不重播淡入；旁白窗口不站人；名牌名字跟着说话人。
extends GutTest

var _art: ArtResolver


func before_each() -> void:
	_art = HdMenuLayout.art


func after_each() -> void:
	HdMenuLayout.art = _art


func _overlay(scale: float) -> StoryOverlay:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	# 名牌底板按美术框样式取最小尺寸；没有解析器时名牌偏小，压不压正文核不出来。
	box.portrait.resolver = ArtResolver.new()
	HdMenuLayout.art = box.portrait.resolver
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = scale
	add_child_autofree(overlay)
	overlay.configure(ArtResolver.new(), box)
	overlay.cue_label = func(cue: StageCue) -> String: return "若昂" if cue.face == 0 else ""
	overlay.begin_event("dos-zh:SNR1.DAT:event:test", StoryPresenterBase.TIER_B, false)
	return overlay


func _say(overlay: StoryOverlay, slot: int, member: int) -> void:
	overlay.select_window(slot, [1, 2] as Array[int])
	overlay.show_portrait(slot, member)
	# C4：核心每句发 StageCue，头像号照原版时只决定名牌。
	var cue: StageCue = StageCue.new()
	cue.face = member
	cue.window = slot
	overlay.apply_cue(cue)


func test_only_current_speaker_stands_on_left() -> void:
	var overlay: StoryOverlay = _overlay(0.0)
	var solo: TextureRect = overlay._solo
	_say(overlay, 1, 19)
	assert_eq(_portraits(overlay), {"speaker": 19}, "母亲说话：只站母亲，三个站位不显示")
	assert_true(solo.visible)
	assert_lt(
		solo.get_global_rect().get_center().x,
		960.0 * overlay.get_viewport().get_visible_rect().size.x / 1920.0,
		"固定在左"
	)
	assert_eq(overlay.text_box.speaker_name, "", "母亲没有可靠名字，不显示名牌")
	_say(overlay, 2, 0)
	assert_eq(_portraits(overlay), {"speaker": 0}, "若昂接话：换成若昂")
	assert_eq(overlay.text_box.speaker_name, "若昂", "名牌跟着说话人")
	var line: FormattedText = FormattedText.new()
	line.text = "要赶快把他背的黑锅摘掉。"
	overlay.text_box.append(line)
	await get_tree().process_frame
	await get_tree().process_frame
	var plate: Control = overlay.text_box.get_node(^"HdSpeaker")
	assert_true(plate.visible, "若昂有名牌")
	assert_false(
		plate.get_global_rect().intersects(overlay.text_box._body.get_global_rect()),
		"名牌不压正文：%s / %s" % [plate.get_global_rect(), overlay.text_box._body.get_global_rect()]
	)
	overlay.select_window(1, [1, 2] as Array[int])
	assert_eq(_portraits(overlay), {"speaker": 19}, "回到母亲的窗口：换回母亲")
	_say(overlay, 1, 33)
	assert_eq(_portraits(overlay), {"speaker": 33}, "阿尔伯特登场：换成阿尔伯特")
	overlay.select_window(0, [0] as Array[int])
	assert_false(solo.visible, "旁白不站人")
	assert_eq(overlay.text_box.speaker_name, "")


func test_same_speaker_does_not_replay_fade() -> void:
	var overlay: StoryOverlay = _overlay(1.0)
	var solo: TextureRect = overlay._solo
	_say(overlay, 1, 19)
	await wait_seconds(0.5)
	assert_almost_eq(solo.modulate.a, 1.0, 0.01, "淡入结束")
	_say(overlay, 1, 19)
	assert_almost_eq(solo.modulate.a, 1.0, 0.01, "同一人连着说话：立绘不动")
	_say(overlay, 2, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_lt(solo.modulate.a, 1.0, "换人：先淡出，不硬切")
	await wait_seconds(0.6)
	assert_almost_eq(solo.modulate.a, 1.0, 0.01, "新说话人淡入完成")
	assert_almost_eq(solo.position, overlay._solo_home, Vector2.ONE * 0.5, "滑回站位")


func test_missing_art_shows_no_portrait() -> void:
	var overlay: StoryOverlay = _overlay(0.0)
	_say(overlay, 1, 9999)
	assert_false(overlay._solo.visible, "缺图的人不站占位剪影")
	assert_false(_portraits(overlay).has("speaker"))


func _portraits(overlay: StoryOverlay) -> Dictionary:
	var shot: Dictionary = overlay.snapshot()
	var portraits: Dictionary = shot["portraits"]
	return portraits


## 真实顺序：先切到若昂的窗口（左侧位暂时没人），再收到若昂的立绘；淡出与淡入不能互相打架。
func test_window_then_portrait_shows_new_speaker() -> void:
	var overlay: StoryOverlay = _overlay(1.0)
	var solo: TextureRect = overlay._solo
	_say(overlay, 1, 19)
	await wait_seconds(0.5)
	overlay.select_window(2, [1, 2] as Array[int])
	await get_tree().process_frame
	overlay.show_portrait(2, 0)
	await wait_seconds(0.6)
	assert_true(solo.visible, "若昂站出来")
	assert_almost_eq(solo.modulate.a, 1.0, 0.01)
	assert_eq(_portraits(overlay), {"speaker": 0})


## RC13 复测（RCW-0187）：伦敦交船的工匠对白原版不画头像，表里点名“工匠”（NAMED）——不站人，但要挂名牌；
## 下一句旁白名牌收起。
func test_named_speaker_without_portrait_gets_nameplate() -> void:
	var overlay: StoryOverlay = _overlay(0.0)
	overlay.cue_label = func(cue: StageCue) -> String:
		return "工匠" if cue.kind == StageCue.Kind.NAMED else ""
	overlay.select_window(1, [1] as Array[int])
	var cue: StageCue = StageCue.new()
	cue.kind = StageCue.Kind.NAMED
	cue.window = 1
	overlay.apply_cue(cue)
	assert_false(overlay._solo.visible, "工匠没有立绘，不站人")
	assert_eq(overlay.text_box.speaker_name, "工匠")
	var narration: StageCue = StageCue.new()
	narration.window = 0
	overlay.select_window(0, [0] as Array[int])
	overlay.apply_cue(narration)
	assert_eq(overlay.text_box.speaker_name, "", "旁白不挂名牌")
