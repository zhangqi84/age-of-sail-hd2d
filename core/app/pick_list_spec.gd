# A3 ③ T2 名单＋详情卡（分镜 §5；定稿帧 05 旅馆名单、06 委托名单、13 修理选船）：左表右卡，焦点联动。
# 规则层照旧给选项（option.value 为人物 id、船 uid 或下标），另给每行的展示字段与卡内动作钮；排版归界面。
# 作答：c = await ctx.ui.choose(spec)；c.value 是行值，action_of(c) 是按了哪个动作钮（-1 为直接选行）。
# 经典皮肤退回普通文字菜单（action_of 恒为 -1），flow 照旧接着问子菜单。
class_name PickListSpec
extends MenuSpec

## 右卡种类键（&"person"、&"ship"、&"commission"……），界面按它找各批注册的填卡函数；空为只写名字。
var detail: StringName = &""
## 左表列头（可空）。
var columns: Array[TextRef] = []
## 卡内动作钮：value 各自定，label 为钮上文字；空则只有“选这一行”。
var actions: Array[MenuOption] = []
## 每行的展示字段，与 options 同序；缺的键不画：
## {"icon": StringName 美术 id, "person": Person 头像, "sub": TextRef 次行小字,
##  "value": Variant 右端数值, "warn": bool 右端红字, "muted": bool 右端淡墨,
##  "bar": Vector2i(现值, 上限), "tag": TextRef 名下纸签}
## 名单本身不读、留给填卡函数用的键（经 HdPickList.spec().row(i) 取）：
## {"title": TextRef 卡头全名, "tags": Array[TextRef] 卡头下纸签}；
## 船况卡（detail=&"ship"，ShipyardUi）：{"ship_type": int, "crew": int, "used_space": int,
## "cargo_capacity": int}，耐久取 "bar"；卖船另有 "total": [TextRef 标签, TextRef 金额]（船-11 卡底收购价）。
## 各批另加键请写在这里。
var rows: Array[Dictionary] = []
## 提示条上的动作名（“换人”“选船”“换委托”／“会面”“修理”“听听看”）；不给时用通用的“选择／确认”。
var hint_move: TextRef
var hint_pick: TextRef
## 打开时预选行值等于它的那一行（-1 为第一可选行）。RC-239：修理回选船时停在刚点的那条船。
var focus_value: int = -1
## 选定一行后名单与卡留在画面上（只看不能点），直到下一个菜单打开。RC-239：修理“这船没有毛病”提示期间
## 仍看得到点的是哪条船。
var hold_after_pick: bool = false


static func make_pick(
	key: StringName, entries: Array[MenuOption], detail_kind: StringName = &""
) -> PickListSpec:
	var spec: PickListSpec = PickListSpec.new()
	spec.id = key
	spec.options = entries
	spec.detail = detail_kind
	return spec


## 第 index 行的展示字段；没给就是空字典。
func row(index: int) -> Dictionary:
	return rows[index] if index >= 0 and index < rows.size() else {}


## 按了哪个动作钮：Choice.text 里存动作值；空串（直接选行、取消、经典皮肤）为 -1。
static func action_of(choice: Choice) -> int:
	if (
		choice == null
		or choice.cancelled
		or choice.text.is_empty()
		or not choice.text.is_valid_int()
	):
		return -1
	return choice.text.to_int()


## 界面作答用：选中 value 这一行，按了 action（-1 为直接选行）。
static func answer(value: int, action: int = -1) -> Choice:
	var choice: Choice = Choice.answer(value)
	if action >= 0:
		choice.text = str(action)
	return choice
