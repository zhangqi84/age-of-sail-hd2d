# K15 表现层 · 结局过场分段（#219，docs/art/endings.md 第 2、4、6 节）。
# 把 core 交来的 EndingSpec（kind/param/hero/lines）按原版文本 ID 分成过场段落：
# 主线：章题 → 对白 → 收尾 → 后日谈 → 历史尾声（片尾滚动）→ 终 → 制作名单；
# 爵位到顶：章题 → 授爵 → 制作名单 → 统计卡；退休：章题 → 制作名单 → 统计卡（A4 定稿，用户 11-14 定三类都放名单）。
# 只读 spec 与静态结局目录，不读写游戏状态、不做规则判断、不碰随机。
class_name EndingCutscenePlan
extends RefCounted

const KIND_DEFEAT: StringName = &"defeat"
const KIND_MAIN: StringName = &"main"
const KIND_CAREER: StringName = &"career"
## 终止参数（core EndingFlow）：0Fh 爵位到顶，10h 退休。
const PARAM_DUKE: int = 0x0f
const PARAM_RETIRED: int = 0x10

const SEGMENT_CHAPTER: StringName = &"chapter"
const SEGMENT_DIALOGUE: StringName = &"dialogue"
const SEGMENT_CLOSING: StringName = &"closing"
const SEGMENT_EPILOGUE: StringName = &"epilogue"
const SEGMENT_HISTORY: StringName = &"history"
const SEGMENT_FIN: StringName = &"fin"
const SEGMENT_DUKE: StringName = &"duke"
const SEGMENT_CARD: StringName = &"card"
const SEGMENT_CREDITS: StringName = &"credits"

const CAMERA_HOLD: StringName = &"hold"
const CAMERA_PUSH: StringName = &"push"
const CAMERA_PAN: StringName = &"pan"

const SIDE_NONE: StringName = &""
const SIDE_LEFT: StringName = &"left"
const SIDE_RIGHT: StringName = &"right"

## 说话人表的特殊图号：175D 中由 END 运行时计算（DS1FC2 = 主角槽；DS1FD4+6 = 国籍参数 + 6）。
const SPEAKER_HERO: int = -2
const SPEAKER_MONARCH: int = -3
const SPEAKER_NONE: int = -1
## 主角槽 0..5 的 END 头像与主角槽号相同（175D 用 DS1FC2 直接作图号）。
const HERO_IMAGES: int = 6
## 175D 君主头像 = DS1FD4 + 6（dos-ending-extra-findings.md）；人物身份未核，只显示占位。
const MONARCH_IMAGE_BASE: int = 6

## 说话人表：原版文本 ID → END_PUT 头像图号。来源：研究导出
## exports/text-catalog/dos-v1/uses.json 的 image_parameter / image_expression（六路线 52 条与
## Windows 导出逐项相同，见 dos-ending-runtime-findings.md）。图号不是人物 ID；
## 图号 → 人物的结论见 docs/art/endings.md 第 6 节，本表只存图号。
const SPEAKERS: Dictionary[String, int] = {
	# 若昂（槽 0）：0 若昂，12 若昂之父，13 洛克。
	"dos-zh:END.EXE:byte:000094FC": 0,
	"dos-zh:END.EXE:byte:00009511": 12,
	"dos-zh:END.EXE:byte:00009528": 0,
	"dos-zh:END.EXE:byte:00009543": 12,
	"dos-zh:END.EXE:byte:00009577": 0,
	"dos-zh:END.EXE:byte:000095B4": 12,
	"dos-zh:END.EXE:byte:000095B9": 12,
	"dos-zh:END.EXE:byte:000095C0": 13,
	"dos-zh:END.EXE:byte:000095C5": 12,
	"dos-zh:END.EXE:byte:000095E6": 13,
	"dos-zh:END.EXE:byte:000095FB": 12,
	"dos-zh:END.EXE:byte:00009608": 12,
	"dos-zh:END.EXE:byte:00009638": 12,
	"dos-zh:END.EXE:byte:00009641": 0,
	# 奥托（槽 2）：2 奥托，14 吉尔巴特，15 亨利 8 世。
	"dos-zh:END.EXE:byte:0000971D": 15,
	"dos-zh:END.EXE:byte:00009749": 2,
	"dos-zh:END.EXE:byte:0000977B": 14,
	"dos-zh:END.EXE:byte:0000978E": 15,
	"dos-zh:END.EXE:byte:000097A1": 14,
	"dos-zh:END.EXE:byte:000097C9": 15,
	"dos-zh:END.EXE:byte:000097D6": 2,
	"dos-zh:END.EXE:byte:000097E3": 15,
	"dos-zh:END.EXE:byte:000097F6": 2,
	"dos-zh:END.EXE:byte:0000982F": 2,
	"dos-zh:END.EXE:byte:00009863": 14,
	"dos-zh:END.EXE:byte:00009874": 15,
	"dos-zh:END.EXE:byte:00009885": 15,
	"dos-zh:END.EXE:byte:000098C9": 2,
	# 恩斯特（槽 3）：3 恩斯特，16 劳拉。
	"dos-zh:END.EXE:byte:00009B60": 3,
	"dos-zh:END.EXE:byte:00009B80": 16,
	"dos-zh:END.EXE:byte:00009B8F": 3,
	"dos-zh:END.EXE:byte:00009BBA": 16,
	"dos-zh:END.EXE:byte:00009BC1": 3,
	"dos-zh:END.EXE:byte:00009BDD": 16,
	"dos-zh:END.EXE:byte:00009BE6": 3,
	"dos-zh:END.EXE:byte:00009C08": 16,
	"dos-zh:END.EXE:byte:00009C15": 3,
	"dos-zh:END.EXE:byte:00009C1E": 16,
	# 皮耶特（槽 4）：4 皮耶特，17 莱昂，18 法雷尔公爵夫人，19 法布利斯，20 凯麦隆。
	"dos-zh:END.EXE:byte:00009933": 4,
	"dos-zh:END.EXE:byte:0000996F": 18,
	"dos-zh:END.EXE:byte:0000998A": 4,
	"dos-zh:END.EXE:byte:000099B5": 18,
	"dos-zh:END.EXE:byte:000099C0": 4,
	"dos-zh:END.EXE:byte:00009A08": 18,
	"dos-zh:END.EXE:byte:00009A19": 4,
	"dos-zh:END.EXE:byte:00009A43": 18,
	"dos-zh:END.EXE:byte:00009A5A": 17,
	"dos-zh:END.EXE:byte:00009A82": 20,
	"dos-zh:END.EXE:byte:00009AA5": 17,
	"dos-zh:END.EXE:byte:00009ABB": 19,
	"dos-zh:END.EXE:byte:00009AE7": 17,
	"dos-zh:END.EXE:byte:00009AEE": 4,
	# 175D 通用授爵：君主（DS1FD4+6）与主角（DS1FC2）交替，末条为旁白。
	"dos-zh:END.EXE:byte:00009CC7": SPEAKER_MONARCH,
	"dos-zh:END.EXE:byte:00009CF4": SPEAKER_HERO,
	"dos-zh:END.EXE:byte:00009CFF": SPEAKER_MONARCH,
	"dos-zh:END.EXE:byte:00009D51": SPEAKER_HERO,
}
## 历史尾声 17 行按原版段首缩进分组，对应四张全景（endings.md 第 3 节 H1..H4）：
## 伊比利亚兴盛 3 行 → 英荷崛起 2 行 → 远航日本 3 行 → 大航海时代与近代史 9 行。
const HISTORY_GROUPS: Array[int] = [3, 2, 3, 9]
const HISTORY_ART: Array[StringName] = [&"ending:h1", &"ending:h2", &"ending:h3", &"ending:h4"]
## 新文案（endings.md 第 4 节，用户 2026-10-17 确认）只出现在后日谈与统计卡末句。
const EPILOGUE_KEY: String = "ending.epilogue.%d"
const CAREER_CLOSING_DUKE: String = "ending.career.closing.ennobled"
const CAREER_CLOSING_RETIRED: String = "ending.career.closing.retired"
const FIN_KEY: String = "ending.fin"
## A4 结-03 入场章题副题（线 3 定稿，用户 11-14 选）：主线按主角槽，生涯按种类；没有文案的路线不写副题。
const CHAPTER_KEY: String = "ending.chapter.%d"
const CHAPTER_ENNOBLED: String = "ending.chapter.ennobled"
const CHAPTER_RETIRED: String = "ending.chapter.retired"


## 过场的一句文字：speaker 为 END 头像图号（-1 表示旁白，不切换立绘）。
class Line:
	extends RefCounted
	var text: TextRef
	var layout: StringName = &"narration"
	var speaker: int = SPEAKER_NONE
	var side: StringName = SIDE_NONE
	## 名牌（A4 结-04）：组合根经 core StageResolver.ending_line 认人后给的名字；旁白为空。
	var name: String = ""
	## 是否来自 core spec（false 为本层追加的新文案或“终”）。
	var from_spec: bool = true
	## 在 spec.lines 中的序号，追加行为 -1。
	var spec_index: int = -1


## 过场的一段：一张画面 + 若干句文字；跳过只结束当前段。
class Segment:
	extends RefCounted
	var id: StringName
	var art: StringName = &""
	var camera: StringName = CAMERA_HOLD
	var lines: Array[Line] = []
	## 对白段立绘：左为主角一方，右为对方（图号，-1 为空）。
	var left: int = SPEAKER_NONE
	var right: int = SPEAKER_NONE
	## 历史尾声：每组行数（与 lines 对齐），每组一张全景。
	var groups: Array[int] = []
	var group_art: Array[StringName] = []


## 由 spec 与静态结局目录生成段落。name_arg 为后日谈/末句中的 {名}（玩家起的名字）；
## duke_nation 为 175D 君主头像的国籍参数（-1 表示未知）；names 为“头像图号 → 名牌文字”（可缺，缺了不挂名牌）。
static func build(
	spec: Dictionary,
	catalog: Dictionary,
	name_arg: Variant,
	duke_nation: int = -1,
	names: Callable = Callable()
) -> Array[Segment]:
	var kind: StringName = StringName(str(spec.get("kind", KIND_MAIN)))
	if kind == KIND_DEFEAT:
		return [_segment(SEGMENT_CARD, &"ending:r_epilogue")]
	var param: int = spec.get("param", -1)
	var hero: int = spec.get("hero", -1)
	# 主线路线键即主角槽（END DS1FC2）；生涯结束用当前主角。
	var slot: int = param if kind == KIND_MAIN else hero
	var lines: Array[Line] = _lines(spec, slot, duke_nation)
	if names.is_valid():
		for line: Line in lines:
			if line.speaker >= 0:
				var label: String = names.call(line.speaker)
				line.name = label
	var result: Array[Segment] = [_chapter(kind, param)]
	if kind == KIND_CAREER:
		result.append_array(_career(param, slot, lines, name_arg))
	else:
		result.append_array(_main(param, lines, catalog, name_arg))
		result.append(_segment(SEGMENT_CREDITS, &""))
	return result


## 入场章题：黑底金线，主角全名由表现层取，这里只放副题一句（没有副题文案时为空段）。
static func _chapter(kind: StringName, param: int) -> Segment:
	var chapter: Segment = _segment(SEGMENT_CHAPTER, &"")
	var key: String = ""
	if kind == KIND_MAIN and param >= 0 and param < HERO_IMAGES:
		key = CHAPTER_KEY % param
	elif kind == KIND_CAREER:
		key = CHAPTER_ENNOBLED if param == PARAM_DUKE else CHAPTER_RETIRED
	if not key.is_empty():
		chapter.lines.append(_added(TextRef.ui(key)))
	return chapter


## 头像图号 → 美术 ID：主角槽用已验收的半身立绘，其余人物等立绘交付后按图号补齐。
static func portrait_art(image: int) -> StringName:
	if image < 0:
		return &""
	if image < HERO_IMAGES:
		return StringName("original:person:%d:bust" % image)
	return StringName("ending:speaker:%d" % image)


static func _lines(spec: Dictionary, hero: int, duke_nation: int) -> Array[Line]:
	var result: Array[Line] = []
	var rows: Array = spec.get("lines", [])
	for index: int in rows.size():
		var row: Dictionary = rows[index]
		var line: Line = Line.new()
		line.text = row["text"]
		line.layout = StringName(str(row.get("layout", "narration")))
		line.spec_index = index
		var image: int = SPEAKERS.get(String(line.text.id), SPEAKER_NONE)
		if image == SPEAKER_HERO:
			image = hero if hero >= 0 and hero < HERO_IMAGES else SPEAKER_NONE
			line.side = SIDE_LEFT
		elif image == SPEAKER_MONARCH:
			image = MONARCH_IMAGE_BASE + duke_nation if duke_nation >= 0 else SPEAKER_NONE
			line.side = SIDE_RIGHT
		elif image >= 0:
			line.side = SIDE_LEFT if image == hero else SIDE_RIGHT
		line.speaker = image
		result.append(line)
	return result


static func _main(
	param: int, lines: Array[Line], catalog: Dictionary, name_arg: Variant
) -> Array[Segment]:
	var history_ids: Dictionary[String, bool] = {}
	var history_rows: Array = catalog.get("history", [])
	for row: Dictionary in history_rows:
		history_ids[str(row.get("text_id", ""))] = true
	var dialogue: Segment = _segment(SEGMENT_DIALOGUE, _art("e%d_bg", param))
	var closing: Segment = _segment(SEGMENT_CLOSING, _art("e%d_climax", param), CAMERA_PUSH)
	var history: Segment = _segment(SEGMENT_HISTORY, &"", CAMERA_PAN)
	for line: Line in lines:
		if history_ids.has(String(line.text.id)):
			history.lines.append(line)
		elif line.layout in [&"upper", &"lower"]:
			dialogue.lines.append(line)
			if line.side == SIDE_LEFT and dialogue.left == SPEAKER_NONE:
				dialogue.left = line.speaker
			elif line.side == SIDE_RIGHT and dialogue.right == SPEAKER_NONE:
				dialogue.right = line.speaker
		else:
			closing.lines.append(line)
	var result: Array[Segment] = []
	# 卡特琳娜、阿兰原版没有对白，跳过对白段。
	if not dialogue.lines.is_empty():
		result.append(dialogue)
	if not closing.lines.is_empty():
		result.append(closing)
	# 后日谈只为六主角写了文案；内容包新增路线没有对应文案时不显示。
	if param >= 0 and param < HERO_IMAGES:
		var epilogue: Segment = _segment(SEGMENT_EPILOGUE, _art("e%d_epilogue", param), CAMERA_PUSH)
		epilogue.lines.append(_added(TextRef.ui(EPILOGUE_KEY % param, [name_arg])))
		result.append(epilogue)
	if not history.lines.is_empty():
		_group_history(history)
		result.append(history)
	var fin: Segment = _segment(SEGMENT_FIN, &"")
	fin.lines.append(_added(TextRef.ui(FIN_KEY)))
	result.append(fin)
	return result


static func _career(param: int, hero: int, lines: Array[Line], name_arg: Variant) -> Array[Segment]:
	var result: Array[Segment] = []
	var card: Segment = _segment(SEGMENT_CARD, &"ending:r_epilogue")
	var closing_key: String = CAREER_CLOSING_RETIRED
	if param == PARAM_DUKE:
		# 授爵背景 + 主角立绘；175D 只在 core 已绑定时出现在 spec 里（#158，未绑定不显示）。
		var duke: Segment = _segment(SEGMENT_DUKE, &"ending:d_bg")
		duke.left = hero if hero >= 0 and hero < HERO_IMAGES else SPEAKER_NONE
		for line: Line in lines:
			if not String(line.text.id).begins_with("ui:"):
				duke.lines.append(line)
				if line.side == SIDE_RIGHT and duke.right == SPEAKER_NONE:
					duke.right = line.speaker
		result.append(duke)
		card.art = &"ending:d_epilogue"
		closing_key = CAREER_CLOSING_DUKE
	for line: Line in lines:
		if String(line.text.id).begins_with("ui:"):
			card.lines.append(line)
	if param in [PARAM_DUKE, PARAM_RETIRED]:
		card.lines.append(_added(TextRef.ui(closing_key, [name_arg])))
	# 制作名单在统计卡之前（统计卡是最后一屏，点“回到标题”收尾）。
	result.append(_segment(SEGMENT_CREDITS, &""))
	result.append(card)
	return result


static func _group_history(history: Segment) -> void:
	var total: int = history.lines.size()
	var sizes: Array[int] = []
	var expected: int = 0
	for size: int in HISTORY_GROUPS:
		expected += size
	if total == expected:
		sizes.assign(HISTORY_GROUPS)
	else:
		# 内容包改动历史行数时平均分到四张全景，余数放在前面的组。
		var count: int = mini(HISTORY_ART.size(), total)
		for index: int in count:
			sizes.append(floori(float(total) / float(count)) + (1 if index < total % count else 0))
	history.groups = sizes
	for index: int in sizes.size():
		history.group_art.append(HISTORY_ART[index])
	history.art = history.group_art[0] if not history.group_art.is_empty() else &""


static func _segment(id: StringName, art: StringName, camera: StringName = CAMERA_HOLD) -> Segment:
	var segment: Segment = Segment.new()
	segment.id = id
	segment.art = art
	segment.camera = camera
	return segment


static func _added(text: TextRef) -> Line:
	var line: Line = Line.new()
	line.text = text
	line.from_spec = false
	return line


## 插画 ID 与 content/art/shared/endings/manifest.json 的键同名，前缀 ending:。
static func _art(pattern: String, param: int) -> StringName:
	return StringName("ending:" + pattern % param)
