# 验收：无（RC-283，A 级剧情三人站位版式按说话人挂名牌、分亮暗）
# 奥托伦敦王宫开场（SNR3:00000036）：以前只有带〔署名〕的第一句有名牌，之后名牌空着，两侧同亮。
# 三人站位版式也照 StageCue 挂名牌：说话人站位上有立绘才挂（与单人版式同一规则），说话人亮、听者压到 0.45（用户 11-12 选）。
extends GutTest


class PortraitArt:
	extends ArtResolver

	func resolve(id: StringName, _art_set: StringName = &"classic") -> Resource:
		return PlaceholderTexture2D.new() if String(id).begins_with("original:portrait:") else null


func test_tier_a_stands_show_speaker_nameplate_and_dim_listener() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	add_child_autofree(overlay)
	overlay.configure(PortraitArt.new(), box)
	overlay.cue_label = func(cue: StageCue) -> String: return str(cue.name)
	overlay.begin_event("dos-zh:SNR3.DAT:event:00000036", StoryPresenterBase.TIER_A, false)
	assert_false(overlay._solo_mode(), "HD 下 A 级用三人站位版式")
	# 国王在右（窗口 1），奥托在左（窗口 2）。
	overlay.open_window(1, [1] as Array[int])
	overlay.show_portrait(1, 27)
	overlay.open_window(2, [1, 2] as Array[int])
	overlay.show_portrait(2, 4)
	# 国王说话（无署名的后续句）。
	overlay.select_window(1, [1, 2] as Array[int])
	overlay.apply_cue(_cue(27, "亨利8世"))
	assert_eq(box.speaker_name, "亨利8世", "无署名的句子也挂名牌")
	var right: TextureRect = overlay._stands[StoryOverlay.STAND_RIGHT]
	var left: TextureRect = overlay._stands[StoryOverlay.STAND_LEFT]
	assert_eq(right.self_modulate, Color.WHITE, "说话人亮")
	var dim: float = StoryOverlay.LISTENER_BRIGHTNESS
	assert_eq(dim, 0.45, "用户选听者压到 0.45")
	assert_eq(left.self_modulate, Color(dim, dim, dim), "听者暗")
	# 奥托回话。
	overlay.select_window(2, [1, 2] as Array[int])
	overlay.apply_cue(_cue(4, "奥托"))
	assert_eq(box.speaker_name, "奥托", "主角回话挂主角名牌")
	assert_eq(left.self_modulate, Color.WHITE)
	assert_eq(right.self_modulate, Color(dim, dim, dim))
	# 旁白窗口：不挂名牌。
	overlay.select_window(0, [1, 2, 0] as Array[int])
	var narration: StageCue = StageCue.new()
	narration.kind = StageCue.Kind.NARRATION
	overlay.apply_cue(narration)
	assert_eq(box.speaker_name, "", "旁白不挂名牌")


func _cue(face: int, name: String) -> StageCue:
	var cue: StageCue = StageCue.new()
	cue.kind = StageCue.Kind.PERSON
	cue.face = face
	cue.name = name
	return cue
