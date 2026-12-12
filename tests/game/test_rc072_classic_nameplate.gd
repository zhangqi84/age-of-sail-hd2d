# 验收：无（RC-072：RC12、RC13 复测城里泛用路人台词仍没有名牌；通用版式补画名牌）
# HD 通用版式（港内、海上）原先只有剧情版式画名牌，city.prompt_speaker 给的说话人看不到。
# 名牌骑在框上边框、不压正文；收起说话人后名牌消失；像素皮肤不画。
extends GutTest

var _art: ArtResolver


func before_each() -> void:
	_art = HdMenuLayout.art


func after_each() -> void:
	HdMenuLayout.art = _art


func _box() -> GameTextBox:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box.portrait.resolver = ArtResolver.new()
	HdMenuLayout.art = box.portrait.resolver
	return box


func _say(box: GameTextBox, text: String) -> void:
	var line: FormattedText = FormattedText.new()
	line.text = text
	box.append(line)
	await get_tree().process_frame
	await get_tree().process_frame


func test_passerby_line_shows_nameplate_on_classic_box() -> void:
	var box: GameTextBox = _box()
	assert_eq(box.layout, &"classic", "港内台词用通用版式")
	box.set_speaker("路人", null)
	await _say(box, "造船厂里有旧的轻木帆船。")
	var plate: Label = box.get_node(^"HdSpeaker") as Label
	assert_true(plate.visible, "路人台词有名牌")
	assert_eq(plate.text, "路人")
	var panel: Rect2 = box._panel.get_global_rect()
	var tag: Rect2 = plate.get_global_rect()
	assert_lt(tag.position.y, panel.position.y, "名牌骑在框上边框：上沿高过框顶")
	assert_gt(tag.end.y, panel.position.y, "名牌骑在框上边框：下沿压进框里")
	assert_false(
		tag.intersects(box._body.get_global_rect()),
		"名牌不压正文：%s / %s" % [tag, box._body.get_global_rect()]
	)
	box.set_speaker("", null)
	await _say(box, "这里是葡萄牙的首都里斯本港。")
	assert_false(plate.visible, "收起说话人后没有名牌")
