# C4 剧情演出统一解析的结果：这一句谁在说、画哪张头像站哪、名牌写什么。
# 表现层只照这里显示，不再自己认人（RC-044、RC-128、RC-165、RC-175 一脉）。
class_name StageCue
extends RefCounted

## 说话人种类。
enum Kind {
	NARRATION,  ## 旁白：不站人、不挂名牌
	HERO,  ## 主角（id 为人物 id）
	PERSON,  ## 有人物记录的人（id 为人物 id），含参谋
	NOTABLE,  ## 名人：君主、总督等（id 为名人 id）
	WAITRESS,  ## 酒馆女侍（id 为 PubNpc id）
	NAMED,  ## 说话人表给了名字键的配角（name 为 TextRef）
	TITLE,  ## 没有立绘的称呼：港口官员、王宫侍从、卫兵、酒客（name 为 TextRef）
	SILENT,  ## 表里写明不挂名牌（name: null）的人，头像照画
	UNKNOWN,  ## 有头像但认不出是谁：名牌空着，清单交线 3
}

## 认人依据，按解析顺序。
const SOURCE_OVERRIDE: StringName = &"override"
const SOURCE_EVENT: StringName = &"event"
const SOURCE_DEFAULT: StringName = &"default"
const SOURCE_HERO_FACE: StringName = &"hero_face"
const SOURCE_WAITRESS_FACE: StringName = &"waitress_face"
const SOURCE_MONARCH_FACE: StringName = &"monarch_face"
const SOURCE_SIGNATURE: StringName = &"signature"
const SOURCE_NARRATION: StringName = &"narration"
const SOURCE_FACILITY: StringName = &"facility"
const SOURCE_NONE: StringName = &"none"

## 剧情窗口槽对应的站位：0 旁白不站人，1 右（对方），2 左（主角一方），3 中。
const STAND_NONE: StringName = &"none"
const STAND_RIGHT: StringName = &"right"
const STAND_LEFT: StringName = &"left"
const STAND_CENTER: StringName = &"center"
const STANDS: Array[StringName] = [STAND_NONE, STAND_RIGHT, STAND_LEFT, STAND_CENTER]

var kind: Kind = Kind.NARRATION
var source: StringName = SOURCE_NONE
## 人物、名人、女侍的 id；其余为 -1。
var id: int = -1
## 名牌：TextRef（名字键或人名）或 String（玩家自定义名）；null 不挂名牌。
var name: Variant = null
## 名牌取正文开头的〔署名〕（表现层去掉署名、拿它当名牌）。
var signed: bool = false
## 剧情：要画的 KAO 头像号（逐句换人后），-1 不画。设施：-1，立绘按 dialog_kind/dialog_id 取。
var face: int = -1
## 剧情窗口槽（0..3），设施为 -1。
var window: int = -1
var stand: StringName = STAND_NONE
## 设施对白的立绘种类与 id（DialogPortrait.Kind），剧情为 NONE。
var dialog_kind: DialogPortrait.Kind = DialogPortrait.Kind.NONE
var dialog_id: int = -1


func has_portrait() -> bool:
	return face >= 0 or dialog_kind != DialogPortrait.Kind.NONE


func has_name() -> bool:
	return name != null or signed


## 便于用例与诊断：种类、依据、id、头像、窗口。
func summary() -> String:
	return "%s/%s id=%d face=%d window=%d" % [Kind.keys()[kind], source, id, face, window]
