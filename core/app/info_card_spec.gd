# A3 ②b T5 信息卡／结果卡（分镜 §5；定稿帧 03、04 证书、07、09）：只读羊皮纸卡，任意键收起。
# 规则层只按段落交数据，排版归界面；各设施自己填内容，不另造卡片样式（缺段类型找线 4 加）。
# 显示：await ctx.ui.choose(spec)，返回的 Choice 不用看；经典皮肤退回逐行文字菜单。
class_name InfoCardSpec
extends MenuSpec

const MENU: StringName = &"info.card"
## 屏幕居中（结果卡、证书卡）；设施子面板区（命令列右侧，定稿帧 07）。
const PLACE_CENTER: int = 0
const PLACE_PANEL: int = 1
## 段落种类。
const PAIRS: StringName = &"pairs"
const TABLE: StringName = &"table"
const LINES: StringName = &"lines"
const RULE: StringName = &"rule"
## 证书正文居中行与落款（定稿帧 04 证书卡：正文居中，落款居中淡墨）。
const CENTERED: StringName = &"centered"
const SIGN: StringName = &"sign"

## 顶部卷轴标签上的标题用 MenuSpec.title。
## 标题行左侧的国旗或火漆（美术 id，UiSkinHd.texture 能解析的键）；空为不放。
var crest: StringName = &""
var placement: int = PLACE_PANEL
## 卡底：空为羊皮纸卡；填美术 id（如 notice.major.decree 卷轴）换底，证书卡、签文卡用。
var backdrop: StringName = &""
## 标题是按国分件的道具名时去掉末尾国别标记“(P)”（证书卡：国别由落款表达，主导 11-16）。
var plain_title: bool = false
## 段落：每项 {"kind": PAIRS/TABLE/LINES/RULE, "rows": Array}，按添加顺序排。
var sections: Array[Dictionary] = []


func _init() -> void:
	id = MENU
	options = [MenuOption.make(0, TextRef.ui("common.cancel"))]


static func card(
	head: TextRef, crest_id: StringName = &"", where: int = PLACE_PANEL
) -> InfoCardSpec:
	var spec: InfoCardSpec = InfoCardSpec.new()
	spec.title = head
	spec.crest = crest_id
	spec.placement = where
	return spec


## 两栏：每项 [label: TextRef, value: TextRef/String/int, warn: bool = false]；warn 画红字。
func pairs(rows: Array) -> InfoCardSpec:
	sections.append({"kind": PAIRS, "rows": rows})
	return self


## 表：每项 {"icon": StringName, "name": Variant, "value": Variant, "warn": bool,
## "tags": Array[TextRef]}；icon 为行首小图（国旗等），tags 为行尾纸签（同盟、封锁），缺省的键可不写。
func table(rows: Array[Dictionary]) -> InfoCardSpec:
	sections.append({"kind": TABLE, "rows": rows})
	return self


## 正文行（舰队动向、说明），按词折行。
func lines(texts: Array[TextRef]) -> InfoCardSpec:
	sections.append({"kind": LINES, "rows": texts})
	return self


## 居中正文行（证书卡）。
func centered(texts: Array[TextRef]) -> InfoCardSpec:
	sections.append({"kind": CENTERED, "rows": texts})
	return self


## 落款：居中淡墨小字（“葡萄牙国王”）。
func sign(texts: Array[TextRef]) -> InfoCardSpec:
	sections.append({"kind": SIGN, "rows": texts})
	return self


func rule() -> InfoCardSpec:
	sections.append({"kind": RULE, "rows": []})
	return self
