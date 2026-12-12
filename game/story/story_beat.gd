# K15 表现层 · A 级演出描述中的一拍（#204，格式见 docs/story/presentation-format.md）。
# 一拍只描述画面（插图、转场、镜头、音乐）与改写文本键，不改规则、不碰随机。
# 格式第 2 版（剧情 HD 演出 S0）另有 HD-2D 舞台（stage）与人物走位（actors）：有插图的拍照旧显示插图，
# 3D 舞台在插图下面，只在没有插图时露出（用户 2026-10-22 定）。
class_name StoryBeat
extends RefCounted

const CUE_START: StringName = &"start"
const CUE_TEXT: StringName = &"text"
const CUE_END: StringName = &"end"
const TRANSITIONS: Array[StringName] = [&"cut", &"fade", &"crossfade", &"zoom"]
const CAMERA_KINDS: Array[StringName] = [&"hold", &"push_in", &"pull_out", &"pan"]
## 第 2 版：舞台种类（港口外景、海上预设、室内场景）、时间、天气、取景。
const STAGE_KINDS: Array[StringName] = [&"port", &"sea", &"interior"]
const STAGE_TIMES: Array[StringName] = [&"day", &"evening", &"night"]
const STAGE_WEATHERS: Array[StringName] = [&"clear", &"overcast", &"rain", &"storm", &"fog"]
const STAGE_FRAMINGS: Array[StringName] = [&"side", &"overview"]
## 第 2 版：人物朝向与动作（只用现成动作：地图精灵的待机、走路，单挑精灵的攻防与胜负，用户 2026-10-22 定）。
const FACINGS: Array[StringName] = [&"left", &"right", &"up", &"down"]
const ACTIONS: Array[StringName] = [
	&"idle",
	&"walk",
	&"attack_1",
	&"attack_2",
	&"attack_3",
	&"defend_1",
	&"defend_2",
	&"defend_3",
	&"hit",
	&"down",
	&"victory"
]
## 改写文本键前缀：剧情改写文本包 content/text/story_modern/（#220）。
const REWRITE_PREFIX: String = "story:modern."

## 在描述文件 beats 数组中的序号，用于日志与测试核对。
var index: int = -1
var cue: StringName = CUE_TEXT
## cue 为 text 时：原版文本节点的文本 ID（C8 的 text_id）。
var text_id: String = ""
var illustration: StringName = &""
var hide_illustration: bool = false
var transition: StringName = &"fade"
var seconds: float = 0.6
var camera: Dictionary = {}
var music: StringName = &""
## 改写文本键（必须是剧情改写文本包 story:modern. 前缀的新键），原版文本保留不动。
var text_key: StringName = &""
## 改写来源说明：rewrite 表示润色原句，of 为被改写的原版文本 ID。
var text_source: String = ""
var text_of: String = ""
## 第 2 版：舞台（kind、key 必填；time、weather、framing、focus 可选）；空表示不换舞台。
var stage: Dictionary = {}
## 第 2 版：人物走位，每项 id 必填；at、facing、walk_to、action、hide 可选。
var actors: Array[Dictionary] = []
var hide_stage: bool = false
## RC-128：这句台词出现时的说话人立绘头像号与窗口槽（回想重看用，由事件脚本生成）；-1 表示旁白或不明。
var speaker_face: int = -1
var speaker_window: int = -1


## 解析一拍；格式不符返回 null 并记录原因到 errors。
static func parse(raw: Variant, position: int, errors: Array[String]) -> StoryBeat:
	if not raw is Dictionary:
		errors.append("beats[%d] 不是对象" % position)
		return null
	var row: Dictionary = raw
	var beat: StoryBeat = StoryBeat.new()
	beat.index = position
	var cue_name: String = _string(row, "cue")
	if StringName(cue_name) not in [CUE_START, CUE_TEXT, CUE_END]:
		errors.append("beats[%d].cue 无效" % position)
		return null
	beat.cue = StringName(cue_name)
	if beat.cue == CUE_TEXT:
		beat.text_id = _string(row, "text_id")
		if beat.text_id.is_empty():
			errors.append("beats[%d] 缺 text_id" % position)
			return null
	elif row.has("text_id") or row.has("text"):
		errors.append("beats[%d] 只有 text 拍能绑定文本" % position)
		return null
	if row.has("illustration"):
		var art: String = _string(row, "illustration")
		if art.is_empty():
			errors.append("beats[%d].illustration 无效" % position)
			return null
		beat.illustration = StringName(art)
	beat.hide_illustration = row.get("hide_illustration", false) == true
	var transition_name: String = _string(row, "transition", "fade")
	if StringName(transition_name) not in TRANSITIONS:
		errors.append("beats[%d].transition 无效" % position)
		return null
	beat.transition = StringName(transition_name)
	beat.seconds = _number(row, "seconds", 0.6)
	if beat.seconds < 0.0:
		errors.append("beats[%d].seconds 无效" % position)
		return null
	if row.has("camera"):
		var camera_value: Variant = row["camera"]
		if not _valid_camera(camera_value):
			errors.append("beats[%d].camera 无效" % position)
			return null
		var camera_row: Dictionary = camera_value
		beat.camera = camera_row.duplicate(true)
	if row.has("music"):
		var cue_id: String = _string(row, "music")
		if cue_id.is_empty():
			errors.append("beats[%d].music 无效" % position)
			return null
		beat.music = StringName(cue_id)
	if row.has("text"):
		var text_value: Variant = row["text"]
		if not text_value is Dictionary:
			errors.append("beats[%d].text 无效" % position)
			return null
		var replacement: Dictionary = text_value
		var key: String = _string(replacement, "key")
		var source: String = _string(replacement, "source")
		var original: String = _string(replacement, "of")
		# 改写必须是新键并标明来源，且只能改写本拍绑定的原版文本。
		if not key.begins_with(REWRITE_PREFIX) or source != "rewrite" or original != beat.text_id:
			errors.append("beats[%d].text 来源标注无效" % position)
			return null
		beat.text_key = StringName(key)
		beat.text_source = source
		beat.text_of = original
	if row.has("speaker"):
		if beat.cue != CUE_TEXT or not _parse_speaker(beat, row["speaker"]):
			errors.append("beats[%d].speaker 无效" % position)
			return null
	if not _parse_stage(beat, row, position, errors):
		return null
	return beat


static func _parse_speaker(beat: StoryBeat, value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var row: Dictionary = value
	var face: Variant = row.get("face")
	var window: Variant = row.get("window")
	# JSON 数字读进来是 float，按整数核对。
	if not (face is float or face is int) or not (window is float or window is int):
		return false
	var face_number: float = face
	var window_number: float = window
	if face_number != floorf(face_number) or window_number != floorf(window_number):
		return false
	if face_number < 0 or window_number < 1 or window_number > 3:
		return false
	beat.speaker_face = int(face_number)
	beat.speaker_window = int(window_number)
	return true


## 第 2 版字段：stage、actors、hide_stage。
static func _parse_stage(
	beat: StoryBeat, row: Dictionary, position: int, errors: Array[String]
) -> bool:
	beat.hide_stage = row.get("hide_stage", false) == true
	if row.has("stage"):
		var stage_value: Variant = row["stage"]
		if not _valid_stage(stage_value):
			errors.append("beats[%d].stage 无效" % position)
			return false
		var stage_row: Dictionary = stage_value
		beat.stage = stage_row.duplicate(true)
	if row.has("actors"):
		var list_value: Variant = row["actors"]
		if not list_value is Array:
			errors.append("beats[%d].actors 不是数组" % position)
			return false
		var list: Array = list_value
		for item: Variant in list:
			if not _valid_actor(item):
				errors.append("beats[%d].actors 有无效项" % position)
				return false
			var actor: Dictionary = item
			beat.actors.append(actor.duplicate(true))
	return true


static func _valid_stage(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var row: Dictionary = raw
	if StringName(_string(row, "kind")) not in STAGE_KINDS or _string(row, "key").is_empty():
		return false
	var choices: Dictionary = {
		"time": STAGE_TIMES, "weather": STAGE_WEATHERS, "framing": STAGE_FRAMINGS
	}
	for key: String in choices:
		var allowed: Array[StringName] = choices[key]
		if row.has(key) and StringName(_string(row, key)) not in allowed:
			return false
	return not row.has("focus") or _valid_cell(row["focus"])


## 人物：id 为 hero、person:<编号> 或 npc:<键>；at、walk_to 为格坐标。
static func _valid_actor(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var row: Dictionary = raw
	var id: String = _string(row, "id")
	var pattern: RegEx = RegEx.create_from_string("^(hero|person:[0-9]+|npc:[a-z0-9_:]+)$")
	if pattern.search(id) == null:
		return false
	for key: String in ["at", "walk_to"]:
		if row.has(key) and not _valid_cell(row[key]):
			return false
	if row.has("facing") and StringName(_string(row, "facing")) not in FACINGS:
		return false
	if row.has("action") and StringName(_string(row, "action")) not in ACTIONS:
		return false
	return not row.has("hide") or row["hide"] is bool


## 格坐标：两个非负整数（JSON 数字读进来是浮点，须为整数值）。
static func _valid_cell(raw: Variant) -> bool:
	if not raw is Array:
		return false
	var pair: Array = raw
	if pair.size() != 2:
		return false
	for value: Variant in pair:
		if not (value is float or value is int):
			return false
		var number: float = value
		if number < 0.0 or number != floorf(number):
			return false
	return true


## 是否用到第 2 版字段（第 1 版文件不得出现）。
func uses_format_2() -> bool:
	return not stage.is_empty() or not actors.is_empty() or hide_stage


## 镜头：kind 必填；to_scale、seconds 为数值；offset 为两个数（相对画面宽高）。
static func _valid_camera(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var row: Dictionary = raw
	if StringName(_string(row, "kind")) not in CAMERA_KINDS:
		return false
	for key: String in ["to_scale", "seconds"]:
		if row.has(key) and not (row[key] is float or row[key] is int):
			return false
	if row.has("offset"):
		var offset: Variant = row["offset"]
		if not offset is Array:
			return false
		var pair: Array = offset
		if pair.size() != 2:
			return false
		for value: Variant in pair:
			if not (value is float or value is int):
				return false
	return true


static func _string(row: Dictionary, key: String, fallback: String = "") -> String:
	var value: Variant = row.get(key, fallback)
	if value is String:
		var text: String = value
		return text
	return ""


static func _number(row: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = row.get(key, fallback)
	if value is float or value is int:
		var number: float = value
		return number
	return -1.0
