# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# ART-12 契约 29：UiPort.show_portrait 的身份由组合根按当前状态现算成立绘 ID，画在右下或左上，
# 两处可同时显示，留到同一位置收到 NONE（原版关窗）为止；菜单期间仍在，回到地图输入时收起。
extends GutTest

var state: GameState
var none: Callable = func(_port: int) -> int: return -1


func before_each() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	state = GameState.from_dict(data.initial_state())


func test_dialog_ids_follow_current_state() -> void:
	var hero: Person = state.person(state.player.hero_id)
	assert_eq(
		PortraitIds.dialog(state, DialogPortrait.Kind.HERO, -1, none),
		PortraitIds.person(hero, PortraitIds.nation(hero, none))
	)
	hero.portrait_selector = 41
	for kind: DialogPortrait.Kind in [
		DialogPortrait.Kind.PERSON,
		DialogPortrait.Kind.ADVISOR_MATE_FIRST,
		DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST
	]:
		assert_eq(
			PortraitIds.dialog(state, kind, hero.id, none),
			&"original:portrait:41",
			"人物槽位换脸后按当前 selector 取"
		)
	var king: Notable = _notable(DialogPortrait.king_notable(0))
	assert_not_null(king, "名人第 10 条是葡萄牙国王")
	assert_eq(
		PortraitIds.dialog(state, DialogPortrait.Kind.KING, 0, none), PortraitIds.notable(king)
	)
	var resident: Notable = state.notables[0]
	assert_eq(
		PortraitIds.dialog(state, DialogPortrait.Kind.RESIDENT, resident.id, none),
		PortraitIds.notable(resident)
	)
	assert_eq(
		PortraitIds.dialog(state, DialogPortrait.Kind.FACE, 97, none), &"original:portrait:97"
	)
	assert_eq(
		PortraitIds.dialog(state, DialogPortrait.Kind.RANDOM, 0xC000 | 8, none),
		StringName("modern:portrait:generic:0:%d" % (8 % PortraitIds.GENERIC_POOL))
	)
	assert_eq(PortraitIds.dialog(state, DialogPortrait.Kind.REGION, 3, none), &"original:region:3")
	assert_eq(
		PortraitIds.dialog(state, DialogPortrait.Kind.WAITRESS, 4, none),
		&"original:portrait:101",
		"RC-075：女侍按 7EAC 画脸谱 61h+序号"
	)
	assert_eq(PortraitIds.dialog(state, DialogPortrait.Kind.RESIDENT, 9999, none), &"")
	assert_eq(PortraitIds.dialog(state, DialogPortrait.Kind.NONE, 0, none), &"")


func test_advisor_orders_and_random_face() -> void:
	var ids: Array[int] = []
	for identity: int in state.party.person_ids:
		if identity >= 0 and identity != state.player.hero_id:
			ids.append(identity)
	if ids.size() < 2:
		pending("合成数据名册不足两人")
		return
	state.person(ids[0]).post = Person.Post.ACCOUNTANT
	state.person(ids[1]).post = Person.Post.FIRST_MATE
	assert_eq(DialogPortrait.advisor(state, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST), ids[0])
	assert_eq(DialogPortrait.advisor(state, DialogPortrait.Kind.ADVISOR_MATE_FIRST), ids[1])
	var rng: GameRng = GameRng.create_main(7)
	var copy: GameRng = GameRng.create_main(7)
	var face: int = DialogPortrait.random_face(rng, &"test")
	var selector: int = copy.roll(0x3FFF, &"") | 0xC000
	var face_set: int = copy.roll(7, &"")
	assert_eq(face, selector | (face_set << 16), "R(3FFFh) 置高两位，再 7CB9 的 R(7) 选零件组")
	assert_eq(face & 0xFFFF, selector)
	assert_eq(DialogPortrait.face_set(face), face_set)


func test_two_slots_stay_until_none_or_map_input() -> void:
	var original_size: Vector2i = get_window().size
	get_window().size = Vector2i(1280, 720)
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var layer: DialogPortraits = DialogPortraits.new()
	add_child_autofree(layer)
	layer.resolver = _art()
	var interaction: GameInteraction = GameInteraction.new(null, box)
	interaction.portraits = layer
	var asked: Array[Array] = []
	interaction.portrait_key = func(kind: DialogPortrait.Kind, id: int) -> StringName:
		asked.append([kind, id])
		return &"original:region:5"
	var lower: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
	var upper: DialogPortrait.Slot = DialogPortrait.Slot.UPPER_LEFT
	interaction.show_portrait(DialogPortrait.Kind.PERSON, 12, lower)
	interaction.show_portrait(DialogPortrait.Kind.HERO, -1, upper)
	assert_eq(asked, [[DialogPortrait.Kind.PERSON, 12], [DialogPortrait.Kind.HERO, -1]])
	assert_true(layer.is_showing(lower) and layer.is_showing(upper), "两处同时显示")
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	assert_lt(layer.slot_rect(upper).get_center().x, viewport.x * 0.5, "左上")
	assert_gt(layer.slot_rect(lower).get_center().x, viewport.x * 0.5, "右下")
	interaction.show_portrait(DialogPortrait.Kind.NONE, -1, upper)
	assert_false(layer.is_showing(upper), "NONE 只收起该位置")
	assert_true(layer.is_showing(lower))
	assert_eq(asked.size(), 2, "NONE 不求立绘")
	await interaction.city_input()
	assert_false(layer.is_showing(lower), "回到城市输入时收起")
	get_window().size = original_size


func test_without_layer_or_key_nothing_is_shown() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var interaction: GameInteraction = GameInteraction.new(null, box)
	interaction.show_portrait(DialogPortrait.Kind.HERO, -1, DialogPortrait.Slot.LOWER_RIGHT)
	var layer: DialogPortraits = DialogPortraits.new()
	add_child_autofree(layer)
	layer.resolver = _art()
	interaction.portraits = layer
	interaction.show_portrait(DialogPortrait.Kind.HERO, -1, DialogPortrait.Slot.LOWER_RIGHT)
	assert_false(layer.is_showing(DialogPortrait.Slot.LOWER_RIGHT), "未注入换算时不显示")


func _notable(identifier: int) -> Notable:
	for entry: Notable in state.notables:
		if entry.id == identifier:
			return entry
	return null


## 一张 2×2 的 PNG 登记成 original:portrait:5 与 original:region:5。
func _art() -> ArtResolver:
	var root: String = "user://test_dialog_portrait"
	DirAccess.make_dir_recursive_absolute(root.path_join("shared"))
	var image: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	image.save_png(root.path_join("shared/face.png"))
	var file: FileAccess = FileAccess.open(root.path_join("shared/index.json"), FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{"assets": {"original:portrait:5": "face.png", "original:region:5": "face.png"}}
		)
	)
	file.close()
	return ArtResolver.new("res://data", root)


## 名签跟着最近画出、仍在场的说话人：先右下对方，再左上主角说话；主角收起后回到对方。
func test_speaker_follows_latest_present_slot() -> void:
	var layer: DialogPortraits = DialogPortraits.new()
	add_child_autofree(layer)
	var heard: Array[Array] = []
	layer.speaker_changed.connect(
		func(active: bool, display_name: String, stable_id: StringName) -> void:
			heard.append([active, display_name, stable_id])
	)
	var lower: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
	var upper: DialogPortrait.Slot = DialogPortrait.Slot.UPPER_LEFT
	layer.show_portrait(lower, &"original:portrait:41", "卡塔丽娜")
	layer.show_portrait(upper, &"", "若昂")
	assert_eq(layer.speaker_name(), "若昂", "没有立绘图也照样记说话人")
	layer.show_portrait(upper, &"", "", false)
	assert_eq(layer.speaker_name(), "卡塔丽娜")
	layer.clear()
	assert_eq(layer.speaker_slot(), -1)
	assert_eq(
		heard,
		[
			[true, "卡塔丽娜", &"original:portrait:41"],
			[true, "若昂", &""],
			[true, "卡塔丽娜", &"original:portrait:41"],
			[false, "", &""],
		]
	)


## RC-165：设施对白挂像章时（muted 为真）不画两个立绘框，说话人照记；不再 muted 时框回来。
func test_muted_hides_slots_but_keeps_speaker() -> void:
	var layer: DialogPortraits = DialogPortraits.new()
	add_child_autofree(layer)
	layer.resolver = _art()
	var muted: Array[bool] = [true]
	layer.muted = func() -> bool: return muted[0]
	layer.show_portrait(DialogPortrait.Slot.LOWER_RIGHT, &"original:region:5", "里斯本")
	assert_false(layer.is_showing(DialogPortrait.Slot.LOWER_RIGHT))
	assert_eq(layer.speaker_id(), &"original:region:5")
	assert_eq(layer.speaker_name(), "里斯本")
	muted[0] = false
	await get_tree().process_frame
	assert_true(layer.is_showing(DialogPortrait.Slot.LOWER_RIGHT), "离开设施后照常画右下框")


## RC-123～125：有立绘的说话人有名字时显示名字，没名字（如大副先说）时显示设施称呼（方案 B）。
## 随机脸由宿主给名字“酒客”（RC-165，见 test_rc165_random_patron_nameplate）。
func test_facility_nameplate_uses_dialog_speaker_then_returns() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.open_facility(ArtResolver.new(), &"pub", 0, "里斯本", "酒馆", "", 0, &"lisbon", "老板")
	view.set_dialog_speaker(true, "若昂")
	assert_eq(view.nameplate.text, "若昂")
	view.set_dialog_speaker(true, "")
	assert_eq(view.nameplate.text, "老板", "RC-123～125：说话人没有名字时名牌退回设施称呼")
	view.set_dialog_speaker(false, "")
	assert_eq(view.nameplate.text, "老板", "没有立绘说话人时回到设施称呼")


## D2：HD 下没有台词时对话框收起，名签跟着收起，不单独浮在画面上。
func test_hd_nameplate_hides_with_dialogue() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.open_facility(ArtResolver.new(), &"bank", 0, "里斯本", "银行", "", 0, &"lisbon", "店员")
	view.dialogue.hide()
	assert_false(view.nameplate.visible, "对话框收起时名签也收起")
	view.dialogue.show()
	assert_true(view.nameplate.visible, "有台词时名签回来")


## RC-048：女侍出现时名牌改称女侍，回到酒馆主菜单恢复“老板”。
func test_nameplate_follows_barmaid() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.open_facility(ArtResolver.new(), &"pub", 0, "里斯本", "酒馆", "", 0, &"lisbon", "老板")
	view.barmaid_caption = "酒吧女侍"
	view.barmaid.texture = ImageTexture.create_from_image(
		Image.create(4, 4, false, Image.FORMAT_RGBA8)
	)
	view.current_menu = &"pub.waitress"
	assert_eq(view.nameplate.text, "酒吧女侍")
	view.current_menu = &"facility.pub"
	assert_eq(view.nameplate.text, "老板")


## D3/F4：对白框之后被设施布局移动或缩放时，右下头像跟着回到框内。
func test_lower_portrait_follows_moved_anchor() -> void:
	var layer: DialogPortraits = DialogPortraits.new()
	add_child_autofree(layer)
	layer.resolver = _art()
	var box: Array[Rect2] = [Rect2(0, 600, 1920, 300)]
	layer.anchor = func() -> Rect2: return box[0]
	layer.show_portrait(DialogPortrait.Slot.LOWER_RIGHT, &"original:region:5")
	box[0] = Rect2(760, 880, 1140, 180)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(box[0].encloses(layer.slot_rect(DialogPortrait.Slot.LOWER_RIGHT)), "头像在新的对白框里")


## RC-010：HD 设施对白框（1152×184）里，右下头像框连外饰整个落在框内，头像不再缩到 94 像素。
## RC-165 起 HD 下人物改挂像章，右下框只剩地区图在用。
func test_hd_lower_frame_stays_inside_dialogue() -> void:
	var saved_art: ArtResolver = HdMenuLayout.art
	var original_size: Vector2i = get_window().size
	get_window().size = Vector2i(1920, 1080)
	HdMenuLayout.art = _art()
	var layer: DialogPortraits = DialogPortraits.new()
	add_child_autofree(layer)
	layer.resolver = _art()
	var box: Rect2 = Rect2(752, 872, 1152, 184)
	layer.anchor = func() -> Rect2: return box
	layer.show_portrait(DialogPortrait.Slot.LOWER_RIGHT, &"original:region:5")
	await get_tree().process_frame
	var slot: Rect2 = layer.slot_rect(DialogPortrait.Slot.LOWER_RIGHT)
	var ring: float = slot.size.x * DialogPortraits.RING
	assert_true(box.encloses(slot.grow(ring)), "头像框连外饰在对白框内：%s" % [slot.grow(ring)])
	assert_gt(slot.size.x, box.size.y * 0.6, "头像边长按框高放大")
	layer.show_portrait(DialogPortrait.Slot.LOWER_RIGHT, &"original:portrait:5")
	assert_false(layer.is_showing(DialogPortrait.Slot.LOWER_RIGHT), "RC-165：HD 下人物不画右下框")
	HdMenuLayout.art = saved_art
	get_window().size = original_size
