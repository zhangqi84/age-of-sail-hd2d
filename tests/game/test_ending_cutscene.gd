# 需求：REQ-M11-APP、REQ-M13-PRESENT
# 验收：ACC-M11-APP、ACC-M13-PRESENT
# #219：结局过场分段、说话人表、缺图占位、推拉安全区；跳过与快进终态一致，不耗随机、不改状态。
extends HdReleaseTest

const ENDING_SCENE: PackedScene = preload("res://game/scenes/hd2d/ending.tscn")
const END: String = "dos-zh:END.EXE:byte:0000"
## 与原 END 文本 ID 一致的合成目录（只用 ID 与布局，不含原文）。
const DIALOGUE_0: Array[String] = [
	"94FC",
	"9511",
	"9528",
	"9543",
	"9577",
	"95B4",
	"95B9",
	"95C0",
	"95C5",
	"95E6",
	"95FB",
	"9608",
	"9638",
	"9641"
]
const DIALOGUE_2: Array[String] = [
	"971D",
	"9749",
	"977B",
	"978E",
	"97A1",
	"97C9",
	"97D6",
	"97E3",
	"97F6",
	"982F",
	"9863",
	"9874",
	"9885",
	"98C9"
]
const DIALOGUE_3: Array[String] = [
	"9B60", "9B80", "9B8F", "9BBA", "9BC1", "9BDD", "9BE6", "9C08", "9C15", "9C1E"
]
const DIALOGUE_4: Array[String] = [
	"9933",
	"996F",
	"998A",
	"99B5",
	"99C0",
	"9A08",
	"9A19",
	"9A43",
	"9A5A",
	"9A82",
	"9AA5",
	"9ABB",
	"9AE7",
	"9AEE"
]
const ROUTE_CLOSING: Array[String] = ["9648", "96B2", "98D4", "9C27", "9B05", "9C7C"]
const HISTORY: Array[String] = [
	"903C",
	"905B",
	"907A",
	"9089",
	"90A8",
	"90BF",
	"90DE",
	"90FD",
	"9116",
	"9135",
	"9154",
	"9173",
	"9192",
	"91B1",
	"91BA",
	"91D9",
	"91F8"
]
const DUKE: Array[String] = ["9CC7", "9CF4", "9CFF", "9D51", "9D5E"]
const DUKE_LAYOUTS: Array[String] = ["upper", "lower", "upper", "lower", "narration"]
const MAIN_WITH_DIALOGUE: Array[String] = [
	"chapter", "dialogue", "closing", "epilogue", "history", "fin", "credits"
]
const MAIN_WITHOUT_DIALOGUE: Array[String] = [
	"chapter", "closing", "epilogue", "history", "fin", "credits"
]


## 宽松应答：所有提问照常返回；绑定文字框后 show_text 真实等待文字框确认/收起。
class LenientInteraction:
	extends Interaction
	var box: GameTextBox

	func choose(_menu: MenuSpec) -> Choice:
		return _cancelled()

	func confirm(_question: TextRef) -> Choice:
		return _cancelled()

	func input_number(_prompt: TextRef, _min_v: int, _max_v: int) -> Choice:
		return _cancelled()

	func input_name(_prompt: TextRef, _max_cells: int, _initial: TextRef = null) -> Choice:
		return _cancelled()

	func show_text(ref: TextRef) -> Choice:
		if box != null:
			var text: FormattedText = FormattedText.new()
			text.text = String(ref.id)
			await box.present(text)
		return Choice.answer()

	func append_text(_ref: TextRef) -> void:
		pass

	func wait_continue(_page: Array[TextRef]) -> Choice:
		return Choice.answer()

	func pick_on_map(_spec: MapPickSpec) -> Choice:
		return _cancelled()

	func city_input() -> CityCommand:
		return null

	func sea_input() -> SeaCommand:
		return null

	func battle_input(_spec: BattleInputSpec) -> BattleCommand:
		return null

	func duel_input(_spec: DuelInputSpec) -> DuelCommand:
		return null

	func _cancelled() -> Choice:
		var result: Choice = Choice.answer()
		result.cancelled = true
		return result


## 一次过场的观测结果。
class Outcome:
	extends RefCounted
	var completed: bool = false
	var kind: int = -1
	var timeline: Array[String] = []
	var final: Dictionary = {}
	var state_before: Dictionary = {}
	var state_after: Dictionary = {}
	var seeds_before: Array[int] = []
	var seeds_after: Array[int] = []
	var music: Array[String] = []


var _done: bool = false
var _saved_window: Vector2i = Vector2i.ZERO
var _result: FlowResult


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	# 无头运行的窗口只有 64×64：按 1280×720 摆画面，鼠标才点得到控件。
	_saved_window = get_window().size
	get_window().size = Vector2i(1280, 720)


func after_each() -> void:
	await super.after_each()
	get_window().size = _saved_window


static func _dialogue(hero: int) -> Array[String]:
	match hero:
		0:
			return DIALOGUE_0
		2:
			return DIALOGUE_2
		3:
			return DIALOGUE_3
		4:
			return DIALOGUE_4
	return []


static func _row(offset: String, layout: String) -> Dictionary:
	return {"text_id": END + offset, "layout": layout, "image": -1}


static func _catalog() -> Dictionary:
	var routes: Dictionary = {}
	for hero: int in range(6):
		var rows: Array[Dictionary] = []
		var dialogue: Array[String] = _dialogue(hero)
		for index: int in dialogue.size():
			rows.append(_row(dialogue[index], "upper" if index % 2 == 0 else "lower"))
		rows.append(_row(ROUTE_CLOSING[hero], "narration"))
		routes[str(hero)] = rows
	var history: Array[Dictionary] = []
	for offset: String in HISTORY:
		history.append(_row(offset, "narration"))
	var duke: Array[Dictionary] = []
	for index: int in DUKE.size():
		duke.append(_row(DUKE[index], DUKE_LAYOUTS[index]))
	return {"routes": routes, "history": history, "extra_175d": duke}


## 与 core EndingFlow 相同的投影：路线 + 历史；生涯为 175D + 现代统计行。
static func _spec(kind: StringName, param: int, hero: int, bound_duke: bool = true) -> Dictionary:
	var lines: Array[Dictionary] = []
	var offsets: Array[String] = []
	var layouts: Array[String] = []
	if kind == &"main":
		var dialogue: Array[String] = _dialogue(param)
		for index: int in dialogue.size():
			offsets.append(dialogue[index])
			layouts.append("upper" if index % 2 == 0 else "lower")
		offsets.append(ROUTE_CLOSING[param])
		layouts.append("narration")
		for offset: String in HISTORY:
			offsets.append(offset)
			layouts.append("narration")
	elif param == 0x0f and bound_duke:
		offsets.append_array(DUKE)
		layouts.append_array(DUKE_LAYOUTS)
	for index: int in offsets.size():
		lines.append(
			{
				"text": TextRef.of(StringName(END + offsets[index])),
				"layout": StringName(layouts[index]),
				"image": ""
			}
		)
	if kind == &"career":
		for key: String in ["career.title", "career.retired", "stats.title", "stats.money"]:
			lines.append({"text": TextRef.ui("ending." + key), "layout": &"narration", "image": ""})
	return {"kind": kind, "param": param, "hero": hero, "lines": lines}


static func _ids(segments: Array[EndingCutscenePlan.Segment]) -> Array[String]:
	var result: Array[String] = []
	for segment: EndingCutscenePlan.Segment in segments:
		result.append(String(segment.id))
	return result


static func _find(
	segments: Array[EndingCutscenePlan.Segment], id: StringName
) -> EndingCutscenePlan.Segment:
	for segment: EndingCutscenePlan.Segment in segments:
		if segment.id == id:
			return segment
	return null


func test_six_main_routes_segment_order_art_and_epilogue_text() -> void:
	var catalog: Dictionary = _catalog()
	for hero: int in range(6):
		var segments: Array[EndingCutscenePlan.Segment] = EndingCutscenePlan.build(
			_spec(&"main", hero, hero), catalog, "名"
		)
		# 卡特琳娜（1）、阿兰（5）原版没有对白，跳过对白段。
		var expected: Array[String] = (
			MAIN_WITHOUT_DIALOGUE if hero in [1, 5] else MAIN_WITH_DIALOGUE
		)
		assert_eq(_ids(segments), expected, "路线 %d" % hero)
		var closing: EndingCutscenePlan.Segment = _find(segments, &"closing")
		assert_eq(String(closing.art), "ending:e%d_climax" % hero)
		assert_eq(closing.camera, EndingCutscenePlan.CAMERA_PUSH)
		assert_eq(closing.lines.size(), 1)
		assert_eq(String(closing.lines[0].text.id), END + ROUTE_CLOSING[hero])
		var epilogue: EndingCutscenePlan.Segment = _find(segments, &"epilogue")
		assert_eq(String(epilogue.art), "ending:e%d_epilogue" % hero)
		var added: EndingCutscenePlan.Line = epilogue.lines[0]
		assert_eq(String(added.text.id), "ui:ending.epilogue.%d" % hero)
		assert_eq(added.text.args, ["名"])
		assert_false(added.from_spec)
		var history: EndingCutscenePlan.Segment = _find(segments, &"history")
		assert_eq(history.lines.size(), 17)
		assert_eq(history.groups, [3, 2, 3, 9] as Array[int])
		assert_eq(
			history.group_art,
			[&"ending:h1", &"ending:h2", &"ending:h3", &"ending:h4"] as Array[StringName]
		)
		var fin: EndingCutscenePlan.Segment = _find(segments, &"fin")
		assert_eq(String(fin.lines[0].text.id), "ui:ending.fin")
		var chapter: EndingCutscenePlan.Segment = segments[0]
		assert_eq(String(chapter.lines[0].text.id), "ui:ending.chapter.%d" % hero, "章题副题")
		var dialogue: EndingCutscenePlan.Segment = _find(segments, &"dialogue")
		if dialogue == null:
			continue
		assert_eq(String(dialogue.art), "ending:e%d_bg" % hero)
		assert_eq(dialogue.lines.size(), _dialogue(hero).size())
		# 主角一方固定在左，对方在右；每句都有说话人图号。
		assert_eq(dialogue.left, hero)
		for line: EndingCutscenePlan.Line in dialogue.lines:
			assert_true(line.speaker >= 0)
			var side: StringName = (
				EndingCutscenePlan.SIDE_LEFT
				if line.speaker == hero
				else EndingCutscenePlan.SIDE_RIGHT
			)
			assert_eq(line.side, side)


func test_speaker_table_images_match_research_export() -> void:
	# 说话人表抽样：若昂之父 12、洛克 13、吉尔巴特 14、亨利 8 世 15、劳拉 16、凯麦隆 20。
	var table: Dictionary[String, int] = EndingCutscenePlan.SPEAKERS
	assert_eq(table[END + "94FC"], 0)
	assert_eq(table[END + "9511"], 12)
	assert_eq(table[END + "95C0"], 13)
	assert_eq(table[END + "977B"], 14)
	assert_eq(table[END + "971D"], 15)
	assert_eq(table[END + "9B80"], 16)
	assert_eq(table[END + "9A82"], 20)
	var count: int = 0
	for hero: int in [0, 2, 3, 4]:
		var dialogue: Array[String] = _dialogue(hero)
		count += dialogue.size()
		for offset: String in dialogue:
			assert_true(table.has(END + offset), offset)
	# 六路线 52 条带肖像对白全部在表内；收尾旁白不在表内。
	assert_eq(count, 52)
	for offset: String in ROUTE_CLOSING:
		assert_false(table.has(END + offset))
	assert_eq(EndingCutscenePlan.portrait_art(3), &"original:person:3:bust")
	assert_eq(EndingCutscenePlan.portrait_art(12), &"ending:speaker:12")


func test_duke_and_retired_career_sequences() -> void:
	var catalog: Dictionary = _catalog()
	var duke: Array[EndingCutscenePlan.Segment] = EndingCutscenePlan.build(
		_spec(&"career", 0x0f, 2), catalog, "名", 3
	)
	assert_eq(_ids(duke), ["chapter", "duke", "credits", "card"] as Array[String])
	assert_eq(String(duke[0].lines[0].text.id), "ui:ending.chapter.ennobled")
	var grant: EndingCutscenePlan.Segment = duke[1]
	assert_eq(String(grant.art), "ending:d_bg")
	assert_eq(grant.left, 2)
	# 175D：君主图号 = 国籍参数 + 6，主角图号 = 主角槽。
	assert_eq(grant.right, 9)
	assert_eq(grant.lines.size(), 5)
	assert_eq(grant.lines[1].speaker, 2)
	assert_eq(grant.lines[1].side, EndingCutscenePlan.SIDE_LEFT)
	assert_eq(grant.lines[4].speaker, -1)
	var card: EndingCutscenePlan.Segment = duke[3]
	assert_eq(String(card.art), "ending:d_epilogue")
	var closing: EndingCutscenePlan.Line = card.lines.back()
	assert_eq(String(closing.text.id), "ui:ending.career.closing.ennobled")
	assert_eq(closing.text.args, ["名"])
	assert_eq(card.lines.size(), 5)
	# 未绑定 175D（#158）：core 不放五条原文，只显示授爵背景与主角立绘。
	var bare: Array[EndingCutscenePlan.Segment] = EndingCutscenePlan.build(
		_spec(&"career", 0x0f, 2, false), catalog, "名"
	)
	assert_eq(_ids(bare), ["chapter", "duke", "credits", "card"] as Array[String])
	assert_eq(bare[1].lines.size(), 0)
	assert_eq(bare[1].left, 2)
	assert_eq(bare[1].right, -1)
	var retired: Array[EndingCutscenePlan.Segment] = EndingCutscenePlan.build(
		_spec(&"career", 0x10, 0), catalog, "名"
	)
	# 退休：不播历史尾声，章题、制作名单、退休插画 + 统计卡。
	assert_eq(_ids(retired), ["chapter", "credits", "card"] as Array[String])
	assert_eq(String(retired[0].lines[0].text.id), "ui:ending.chapter.retired")
	assert_eq(String(retired[2].art), "ending:r_epilogue")
	var last: EndingCutscenePlan.Line = retired[2].lines.back()
	assert_eq(String(last.text.id), "ui:ending.career.closing.retired")


func test_shared_index_covers_manifest_and_new_text_keys_exist() -> void:
	var index: Dictionary = _json("res://content/art/shared/index.json")
	var assets: Dictionary = index.get("assets", {})
	var manifest: Dictionary = _json("res://content/art/shared/endings/manifest.json")
	var delivered: Dictionary = manifest.get("assets", {})
	for key: String in delivered:
		var row: Dictionary = delivered[key]
		var file: String = row["file"]
		var mapped: String = assets.get("ending:" + key, "")
		assert_eq(mapped, "endings/" + file, key)
	# endings.md 第 3 节 23 张插画，只数指向 endings/ 的条目；
	# ending:speaker:* 是指向人物立绘的别名（#436），不计入插画。
	# 每张另有 8:3 宽幅版 ending:<编号>_83（遮幅之间的可见区用），分开数。
	var count: int = 0
	var wide: int = 0
	for key: String in assets:
		var path: String = str(assets[key])
		if key.begins_with("ending:") and path.begins_with("endings/"):
			if key.ends_with("_83"):
				wide += 1
			else:
				count += 1
	assert_eq(count, 23)
	assert_eq(wide, 23)
	for locale: String in ["zh_hans", "zh_hant"]:
		var pack: Dictionary = _json("res://content/text/ui/%s.json" % locale)
		var entries: Dictionary = pack.get("entries", {})
		for key: String in [
			"ui:ending.epilogue.0",
			"ui:ending.epilogue.5",
			"ui:ending.career.closing.ennobled",
			"ui:ending.career.closing.retired",
			"ui:ending.card.title",
			"ui:ending.card.back",
			"ui:ending.fin",
			"ui:ending.portrait_placeholder"
		]:
			assert_true(entries.has(key), locale + " " + key)
			var entry: Dictionary = entries.get(key, {})
			var note: String = entry.get("source_note", "")
			assert_true(note.contains("非原版"), key)


func test_missing_art_falls_back_to_placeholder_and_camera_stays_in_safe_area() -> void:
	var root: String = "user://ending_cutscene_art"
	DirAccess.make_dir_recursive_absolute(root.path_join("shared/endings"))
	var image: Image = Image.create(16, 9, false, Image.FORMAT_RGBA8)
	image.fill(Color.GREEN)
	image.save_png(root.path_join("shared/endings/e0_bg.png"))
	_write(root.path_join("shared/index.json"), {"assets": {"ending:e0_bg": "endings/e0_bg.png"}})
	_write(
		root.path_join("shared/endings/manifest.json"), {"safe_area": {"push_pull_margin": 0.05}}
	)
	var view: EndingView = _view()
	view.configure(_session(), ArtResolver.new("user://ending_cutscene_none", root), 1.0)
	assert_almost_eq(view.margin, 0.05, 0.0001)
	# 推拉上限：四周裁掉的比例不超过余量；平移后画面仍盖满视口。
	assert_true(view.camera_scale() <= 1.0 / (1.0 - 2.0 * view.margin))
	assert_almost_eq(view.pan_fraction() * 2.0, view.camera_scale() - 1.0, 0.0001)
	view.time_scale = 0.0
	view._show_scene(&"ending:e0_bg", EndingCutscenePlan.CAMERA_PUSH)
	var shot: Dictionary = view.snapshot()
	var placeholder: bool = shot["art_placeholder"]
	var zoom: float = shot["camera_scale"]
	assert_false(placeholder)
	assert_almost_eq(zoom, 1.05, 0.0001)
	view._show_scene(&"ending:h3", EndingCutscenePlan.CAMERA_PAN)
	shot = view.snapshot()
	placeholder = shot["art_placeholder"]
	var art: String = shot["art"]
	var offset: float = shot["camera_offset"]
	assert_true(placeholder)
	assert_eq(art, "ending:h3")
	var viewport: float = view.get_viewport().get_visible_rect().size.x
	assert_true(absf(offset) <= view.pan_fraction() * viewport + 0.01)
	# 未交付立绘的说话人按图号显示占位与标签，不报错。
	view._set_stand(EndingCutscenePlan.SIDE_RIGHT, 12)
	var stands: Dictionary = view.snapshot()["stands"]
	assert_eq(stands, {"right": 12})
	assert_true(view._stand_labels[EndingCutscenePlan.SIDE_RIGHT].visible)


func test_touch_controls_meet_minimum_target() -> void:
	var view: EndingView = _view()
	var minimum: float = UiScale.target(44)
	assert_true(view._skip.custom_minimum_size.y >= minimum - 0.01)
	assert_eq(view._hotspot.anchor_right, 1.0)
	assert_eq(view._hotspot.anchor_bottom, 1.0)


## ACC-M11-APP：六主线、爵位到顶、退休经 EndingFlow 绑定过场，段落序列正确，不耗随机、不改状态。
func test_flow_plays_cutscene_without_rng_or_state_changes() -> void:
	var params: Array[int] = [0, 1, 2, 3, 4, 5, 0x0f, 0x10]
	for param: int in params:
		var expected: Array[String] = MAIN_WITH_DIALOGUE
		if param in [1, 5]:
			expected = MAIN_WITHOUT_DIALOGUE
		elif param == 0x0f:
			expected = ["chapter", "duke", "credits", "card"]
		elif param == 0x10:
			expected = ["chapter", "credits", "card"]
		var outcome: Outcome = await _play(param, "auto")
		assert_eq(outcome.timeline, expected, "参数 %d" % param)
		assert_eq(outcome.kind, FlowResult.Kind.RETURN_TO_TITLE)
		assert_true(outcome.completed)
		assert_eq(outcome.state_after, outcome.state_before)
		assert_eq(outcome.seeds_after, outcome.seeds_before)


## 缺口 #9：主线与爵位到顶放原版 END 两首曲子（请求 1 对白、请求 2 收尾），放完淡出 78h；
## 退休仍是 MAIN 的 14h（D2 第 16 行），不换曲。
func test_original_end_music_cues() -> void:
	for param: int in [0, 1, 0x0f]:
		var outcome: Outcome = await _play(param, "auto")
		assert_eq(
			outcome.music, ["music:1", "music:2", "stop:120"] as Array[String], "参数 %d" % param
		)
	var retired: Outcome = await _play(0x10, "auto")
	assert_false(retired.music.has("music:2"), "退休不换收尾曲：%s" % [retired.music])
	assert_true(retired.music.has("music:20"), "退休照旧 14h")


## 跳过、快进与逐句播放的终态一致（段落、画面、镜头、统计卡），均不改状态。
func test_skip_and_fast_forward_reach_same_final_state() -> void:
	var params: Array[int] = [0, 1, 0x0f, 0x10]
	for param: int in params:
		var plain: Outcome = await _play(param, "auto")
		for mode: String in ["skip", "fast"]:
			var other: Outcome = await _play(param, mode)
			assert_true(other.completed, "%s %d" % [mode, param])
			assert_eq(other.timeline, plain.timeline, "%s %d" % [mode, param])
			assert_eq(other.final, plain.final, "%s %d" % [mode, param])
			assert_eq(other.state_after, other.state_before)
			assert_eq(other.seeds_after, other.seeds_before)
		var segment: String = plain.final["segment"]
		if param in [0, 1]:
			# 主线最后一段是制作名单（滚完停在 logo，回标题后收起）。
			assert_eq(segment, "credits")
		else:
			assert_eq(segment, "card")
			var card: Array = plain.final["card"]
			var first: String = card[0]
			var last: String = card.back()
			assert_eq(first, "ui:ending.card.title")
			var closing: String = (
				"ui:ending.career.closing.ennobled"
				if param == 0x0f
				else "ui:ending.career.closing.retired"
			)
			assert_eq(last, closing)


## 宿主中断（离开舞台）时返回 false，EndingFlow 直接回标题。
func test_leave_interrupts_and_returns_to_title() -> void:
	var outcome: Outcome = await _play(0, "leave")
	assert_false(outcome.completed)
	assert_eq(outcome.kind, FlowResult.Kind.RETURN_TO_TITLE)
	assert_eq(outcome.state_after, outcome.state_before)


## A4 结-12：跳过键先出确认；第一次看只有“跳过这一段／继续观看”，默认焦点“继续观看”；
## 看过之后加“跳过全部”。取消等于继续观看；“跳过这一段”进下一段；“跳过全部”直接放完。
func test_a4_skip_prompt_first_view_and_after_seen() -> void:
	var manual: Array = _manual(1, false)
	var view: EndingView = manual[1]
	assert_true(await _until(func() -> bool: return _segment(view) == "closing"), "进收尾旁白")
	view.request_skip_prompt()
	assert_true(view.skip_prompt.is_open())
	assert_eq(view.skip_prompt.choices, [&"segment", &"continue"] as Array[StringName], "首看两钮")
	await get_tree().process_frame
	assert_eq(view.skip_prompt.focused(), &"continue", "默认焦点继续观看")
	_tap_action(&"app_cancel")
	await get_tree().process_frame
	assert_false(view.skip_prompt.is_open(), "取消收起")
	assert_eq(_segment(view), "closing", "继续观看不跳")
	view.request_skip_prompt()
	await wait_process_frames(2)
	# C2：真实点击（点完确认框即收起、钮被释放，直接用 click_control 的返回值）。
	assert_true(
		await RealInput.click_control(get_tree(), view.skip_prompt.buttons[0]), "点得到“跳过这一段”"
	)
	assert_true(await _until(func() -> bool: return _segment(view) == "epilogue"), "跳过这一段")
	view.set_seen_check(func(_key: String) -> bool: return true)
	view.request_skip_prompt()
	assert_eq(
		view.skip_prompt.choices, [&"segment", &"all", &"continue"] as Array[StringName], "看过加跳过全部"
	)
	await wait_process_frames(2)
	assert_true(await RealInput.click_control(get_tree(), view.skip_prompt.buttons[1]), "点得到“跳过全部”")
	assert_true(await _until(func() -> bool: return _done), "跳过全部直接放完")
	assert_eq(view.timeline, ["chapter", "closing", "epilogue"] as Array[String])
	var outcome: Outcome = manual[2]
	assert_true(outcome.completed)


## A4：键盘 Tab、手柄 Start、鼠标点提示条里的“跳过”都打开跳过确认；提示条按设备换键帽。
func test_a4_skip_opens_from_keyboard_gamepad_and_mouse() -> void:
	var manual: Array = _manual(1, false)
	var view: EndingView = manual[1]
	assert_true(await _until(func() -> bool: return _segment(view) == "closing"))
	for kind: String in ["key", "joy", "mouse"]:
		if kind == "mouse":
			await _click_center(view._skip)
		else:
			_send_menu(kind)
		await get_tree().process_frame
		assert_true(view.skip_prompt.is_open(), kind + " 打开跳过确认")
		var expected: StringName = {"key": &"keyboard", "joy": &"controller", "mouse": &"mouse"}[kind]
		assert_eq(view.device, expected, kind + " 设备")
		var last: Button = view.skip_prompt.buttons[view.skip_prompt.buttons.size() - 1]
		await wait_process_frames(2)
		assert_true(await RealInput.click_control(get_tree(), last), kind + " 点得到“继续观看”")
		await get_tree().process_frame
		assert_false(view.skip_prompt.is_open())
	view.leave()
	await _until(func() -> bool: return _done)


## A4 遮幅：高按 EndingView.BAR 等比折算（720 下各 80），上遮幅里的按键提示条完整落在遮幅内。
func test_a4_letterbox_height_follows_bar_constant() -> void:
	var manual: Array = _manual(0, false)
	var view: EndingView = manual[1]
	var box: GameTextBox = manual[3]
	assert_true(await _until(func() -> bool: return box.active), "对白开始（遮幅已上）")
	await get_tree().process_frame
	var viewport: Vector2 = view._root.size
	var bar: float = roundf(viewport.y * EndingView.BAR / 1080.0)
	assert_eq(view._bars[0].size.y, bar, "上遮幅高")
	assert_eq(view._bars[1].position.y, viewport.y - bar, "下遮幅位置")
	var strip: Rect2 = Rect2(view._hint.strip.position, view._hint.strip.size)
	assert_true(view._hint.strip.visible, "上遮幅有按键提示")
	assert_true(Rect2(0, 0, viewport.x, bar).grow(0.5).encloses(strip), "提示条 %s 在上遮幅内" % strip)
	# 下遮幅放得下两行字幕（720 下遮幅 80）。
	var font: Font = view._subtitle.get_theme_font(&"font")
	var size: int = view._subtitle.get_theme_font_size(&"font_size")
	var spacing: int = view._subtitle.get_theme_constant(&"line_spacing")
	var two: float = font.get_height(size) * 2.0 + spacing
	assert_lte(two, bar, "两行字幕高 %.0f，下遮幅 %.0f" % [two, bar])
	view.leave()
	box.release_for_quit()
	await _until(func() -> bool: return _done)


## A4 结-04：对白名牌经组合根认人（图号 → 名字）；右侧说话人名牌靠右，旁白不挂名牌。
func test_a4_dialogue_nameplate_follows_speaker() -> void:
	var manual: Array = _manual(0, true)
	var view: EndingView = manual[1]
	var box: GameTextBox = manual[3]
	assert_true(await _until(func() -> bool: return box.active), "对白开始")
	var sides: Dictionary = {}
	for step: int in 6:
		var shot: Dictionary = view.snapshot()
		var speaker: String = shot["speaker"]
		var speaking: String = shot["speaking"]
		assert_eq(speaker, "名%d" % view._stand_images.get(StringName(speaking), -9), "名牌对图号")
		assert_eq(box.speaker_name, speaker)
		var right: bool = box.get_meta(&"story_plate_right", false)
		assert_eq(right, speaking == "right")
		sides[speaking] = true
		for press: int in 2:
			box.advance()
			for frame: int in 3:
				await get_tree().process_frame
	assert_true(sides.has("left") and sides.has("right"), "左右都说过话")
	view.leave()
	box.release_for_quit()
	await _until(func() -> bool: return _done)


## 对白里跳过本段：收起文字框后停在收尾旁白等待，不连带把下一段也跳掉（实拍时发现）。
func test_a4_skip_in_dialogue_stops_at_next_segment() -> void:
	var manual: Array = _manual(0, false)
	var view: EndingView = manual[1]
	var box: GameTextBox = manual[3]
	assert_true(await _until(func() -> bool: return box.active), "对白开始")
	view.request_skip()
	assert_true(await _until(func() -> bool: return _segment(view) == "closing"), "进收尾旁白")
	for frame: int in 30:
		await get_tree().process_frame
	assert_eq(_segment(view), "closing", "停在收尾旁白")
	assert_true(view._waiting, "在等玩家翻页")
	view.leave()
	await _until(func() -> bool: return _done)


## A4 结-11：统计卡居中，按 core career_card 列六项；点“回到标题”结束。
func test_a4_career_card_rows_and_back_button() -> void:
	var manual: Array = _manual(0x10, false)
	var view: EndingView = manual[1]
	assert_true(await _until(func() -> bool: return _segment(view) == "credits"), "到制作名单")
	view.request_skip()
	assert_true(await _until(func() -> bool: return _segment(view) == "card"), "到统计卡")
	await get_tree().process_frame
	var texts: Array = view.snapshot()["card"]
	for key: String in ["money", "deposit", "debt", "discoveries", "ships", "duration"]:
		assert_has(texts, "ui:ending.stats.label." + key)
	assert_eq(str(texts[0]), "ui:ending.card.title")
	var card: Control = view._card
	var screen_rect: Rect2 = view.get_viewport().get_visible_rect()
	assert_true(
		screen_rect.encloses(card.get_global_rect()), "卡片整张在画面内 %s" % card.get_global_rect()
	)
	var center: Vector2 = card.get_global_rect().get_center()
	var screen: Vector2 = view.get_viewport().get_visible_rect().size * 0.5
	assert_almost_eq(center.x, screen.x, 2.0, "居中横卡")
	assert_true(view._card_back.custom_minimum_size.y >= UiScale.target(44) - 0.01)
	await _click_center(view._card_back)
	assert_true(await _until(func() -> bool: return _done), "回到标题")
	var outcome: Outcome = manual[2]
	assert_true(outcome.completed)


## 手动播放（真实等待）：返回 [session, view, outcome, box]；names 为真时注入“名<图号>”名牌。
func _manual(param: int, names: bool) -> Array:
	var session: GameSession = _session()
	var interaction: LenientInteraction = session.interaction as LenientInteraction
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var view: EndingView = _view()
	view.attach_text_box(box)
	view.configure(session, ArtResolver.new("user://ending_cutscene_none", "user://none"), 1.0)
	view.set_label_resolver(func(ref: TextRef) -> String: return String(ref.id))
	if names:
		view.set_speaker_names(func(image: int) -> String: return "名%d" % image)
	var outcome: Outcome = Outcome.new()
	session.ending_presenter = func(spec: Dictionary) -> bool:
		interaction.box = box
		var completed: bool = await view.play(spec)
		interaction.box = null
		outcome.completed = completed
		return completed
	if param == 0x0f:
		session.ctx.state.person(session.ctx.state.player.hero_id).nation_id = 0
	_done = false
	_result = null
	_run(session, param)
	# 章题自己停 3 秒；测试里点一下跳过停留。
	_skip_chapter(view)
	return [session, view, outcome, box]


func _skip_chapter(view: EndingView) -> void:
	for frame: int in 600:
		await get_tree().process_frame
		if _segment(view) == "chapter" and view._waiting:
			view.advanced.emit()
			return


func _segment(view: EndingView) -> String:
	return str(view.snapshot()["segment"])


func _until(condition: Callable, frames: int = 600) -> bool:
	for frame: int in frames:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()


func _tap_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


## 按菜单键（跳过）：kind 为 key（键盘）或 joy（手柄），取动作表里第一个对应事件。
func _send_menu(kind: String) -> void:
	for source: InputEvent in InputMap.action_get_events(&"app_menu"):
		var wanted: bool = (
			source is InputEventKey if kind == "key" else source is InputEventJoypadButton
		)
		if not wanted:
			continue
		for pressed: bool in [true, false]:
			var event: InputEvent = source.duplicate()
			if event is InputEventKey:
				(event as InputEventKey).pressed = pressed
			else:
				(event as InputEventJoypadButton).pressed = pressed
			Input.parse_input_event(event)
		Input.flush_buffered_events()
		return
	fail_test("动作表里没有 %s 的菜单键" % kind)


func _click_center(control: Control) -> void:
	assert_true(await RealInput.click_control(get_tree(), control), "%s 可点" % control.name)


func _play(param: int, mode: String) -> Outcome:
	var session: GameSession = _session()
	var interaction: LenientInteraction = session.interaction as LenientInteraction
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var view: EndingView = _view()
	view.attach_text_box(box)
	view.configure(session, ArtResolver.new("user://ending_cutscene_none", "user://none"), 1.0)
	view.set_label_resolver(func(ref: TextRef) -> String: return String(ref.id))
	view.time_scale = 0.0 if mode == "auto" else 1.0
	view.auto_advance = mode == "auto"
	view.fast_forward = mode == "fast"
	var outcome: Outcome = Outcome.new()
	session.ending_presenter = func(spec: Dictionary) -> bool:
		outcome.state_before = session.ctx.state.to_dict()
		outcome.seeds_before = _seeds(session)
		if mode != "auto":
			interaction.box = box
		var completed: bool = await view.play(spec)
		interaction.box = null
		outcome.completed = completed
		outcome.state_after = session.ctx.state.to_dict()
		outcome.seeds_after = _seeds(session)
		outcome.timeline = view.timeline.duplicate()
		outcome.final = view.snapshot()
		return completed
	if param == 0x0f:
		var hero: Person = session.ctx.state.person(session.ctx.state.player.hero_id)
		var nation: int = EndingFlow.DUKE_NATIONALITIES.get(hero.id, 0)
		hero.nation_id = nation
	_done = false
	_result = null
	_run(session, param)
	var frames: int = 0
	while not _done and frames < 2000:
		await get_tree().process_frame
		frames += 1
		if mode == "skip":
			view.request_skip()
		elif mode == "leave" and frames == 3:
			# 组合根退出时先让视图离开，再释放文字框等待（GameShutdown._release_inputs）。
			view.leave()
			box.release_for_quit()
	assert_true(_done, "过场在限定帧数内结束")
	outcome.kind = _result.kind if _result != null else -1
	for event: GameEvent in session.ctx.events.history():
		var data: Dictionary = event.data
		if event.type == &"audio.music":
			var track: int = data["track"]
			outcome.music.append("music:%d" % track)
		elif event.type == &"audio.stop":
			var fade: int = data.get("fade_count", 20)
			outcome.music.append("stop:%d" % fade)
	session.ending_presenter = Callable()
	return outcome


func _run(session: GameSession, param: int) -> void:
	_result = await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, param))
	_done = true


func _session() -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data._ending_sequences = _catalog()
	var session: GameSession = GameSession.new(data, LenientInteraction.new(), EventBus.new())
	assert_true(session.reset_title())
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 123
	return session


func _view() -> EndingView:
	var scene: Node2D = ENDING_SCENE.instantiate()
	add_child_autofree(scene)
	return scene.get_node("View")


func _seeds(session: GameSession) -> Array[int]:
	return [
		session.ctx.rng.main.seed_state,
		session.ctx.rng.story.seed_state,
		session.ctx.rng.ext.seed_state
	]


static func _json(path: String) -> Dictionary:
	var raw: Variant = JSON.parse_string(PackFiles.read_text(path))
	return raw if raw is Dictionary else {}


static func _write(path: String, object: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(object))
	file.close()


## 门槛专项（只用鼠标通关）：鼠标点提示条“跳过”打开确认，再真实点“跳过这一段”就跳。
func test_a4_mouse_skip_prompt_buttons_take_real_clicks() -> void:
	var manual: Array = _manual(1, false)
	var view: EndingView = manual[1]
	assert_true(await _until(func() -> bool: return _segment(view) == "closing"), "进收尾旁白")
	# 指针一动提示条换成鼠标键帽并重排，热区摆好后再点。
	await RealInput.move(get_tree(), view.get_viewport(), Vector2(4, 4))
	await wait_process_frames(4)
	assert_eq(view.device, &"mouse")
	await _click_center(view._skip)
	await get_tree().process_frame
	assert_true(view.skip_prompt.is_open(), "点“跳过”打开确认")
	if not view.skip_prompt.is_open():
		view.leave()
		await _until(func() -> bool: return _done)
		return
	# 点完确认框即收起、钮被释放，不走 _click_center（它点完还要读钮名）。
	var segment: Button = view.skip_prompt.buttons[0]
	assert_true(await RealInput.click_control(get_tree(), segment), "点得到“跳过这一段”")
	assert_true(await _until(func() -> bool: return _segment(view) == "epilogue"), "点“跳过这一段”就跳")
	view.leave()
	await _until(func() -> bool: return _done)


func test_defeat_card_requires_explicit_choice() -> void:
	await _keyboard_defeat_choice()
	await _click_defeat_button(true)
	await _click_defeat_button(false)


func _keyboard_defeat_choice() -> void:
	var session: GameSession = _session()
	var view: EndingView = _view()
	view.configure(session, ArtResolver.new("user://ending_cutscene_none", "user://none"), 1.0)
	view.set_label_resolver(func(ref: TextRef) -> String: return String(ref.id))
	session.ending_presenter = view.play
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"port"), OK)
	_done = false
	_run(session, 0x1a)
	assert_true(await _until(func() -> bool: return view._waiting))
	assert_eq(view.timeline, ["card"])
	var load_button: Button = view._card_builder.load_latest
	assert_not_null(load_button)
	await RealInput.click(get_tree(), view.get_viewport(), Vector2(18, 18))
	assert_false(_done)
	_tap_action(&"app_right")
	assert_true(view._card_back.has_focus())
	_tap_action(&"app_left")
	assert_true(load_button.has_focus())
	_tap_action(&"app_cancel")
	assert_false(_done)
	assert_true(view._card_back.has_focus())
	_tap_action(&"app_confirm")
	assert_true(await _until(func() -> bool: return _done))
	assert_eq(_result.kind, FlowResult.Kind.RETURN_TO_TITLE)
	view.get_parent().queue_free()
	await get_tree().process_frame


func _click_defeat_button(with_save: bool) -> void:
	var session: GameSession = _session()
	var view: EndingView = _view()
	view.configure(session, ArtResolver.new("user://ending_cutscene_none", "user://none"), 1.0)
	view.set_label_resolver(func(ref: TextRef) -> String: return String(ref.id))
	session.ending_presenter = view.play
	var owner: GameState = session.ctx.state
	if with_save:
		assert_eq(SaveEntryFlow.write(session, "slot_03", &"manual", &"port"), OK)
	_done = false
	_run(session, 0x18 if with_save else 0x19)
	assert_true(await _until(func() -> bool: return view._waiting))
	await get_tree().process_frame
	assert_true(view.get_viewport().get_visible_rect().encloses(view._card.get_global_rect()))
	if not with_save:
		assert_null(view._card_builder.load_latest)
	await _click_center(view._card_builder.load_latest if with_save else view._card_back)
	assert_true(await _until(func() -> bool: return _done))
	if with_save:
		assert_eq(_result.kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_ne(session.ctx.state, owner)
	else:
		assert_eq(_result.kind, FlowResult.Kind.RETURN_TO_TITLE)
	view.get_parent().queue_free()
