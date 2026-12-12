# gdlint: disable=max-public-methods
# 接口类：每种作答一个方法，RC-260 加 open_settings 后超过 20 个。
# K13 AP-1：抽象输入，不读写状态或随机。
@abstract class_name Interaction
extends RefCounted

@abstract func choose(menu: MenuSpec) -> Choice

@abstract func confirm(question: TextRef) -> Choice

@abstract func input_number(prompt: TextRef, min_v: int, max_v: int) -> Choice


## RC-260：打开设置面板（环境设定入口），关上才返回。默认当作一个没有选项的 app.options 菜单，
## 测试与无界面驱动照旧按“app.options 取消”作答。
func open_settings() -> Choice:
	return await choose(MenuSpec.make(&"app.options"))


## 买卖用单货柜台（HD 皮肤才有）；默认逐层走。
func trade_desk() -> bool:
	return false


## RC-262：海战战利品用一屏清单（HD 皮肤才有）；默认逐层走。
func loot_desk() -> bool:
	return false


## A3 ⑧ 改造舱室：接下来几问（报价确认、两个数量、确认）的一屏说明；界面可并成一屏按原顺序作答。只影响表现，默认不处理。
func set_cabins(_spec: CabinSpec) -> void:
	pass


## 下一次确认或文字改用账册清单确认卡（用户 11-04）；null 表示照旧。只影响表现，默认不处理。
func set_confirm_card(_card: ConfirmCardSpec) -> void:
	pass


## RC-058：下一次数量输入的单价（界面据此显示合计）；0 表示不显示。只影响表现，默认不处理。
func set_number_unit(_unit: int) -> void:
	pass


## RC-064：下一次数量输入框的初值（如酬金预填现薪）；负数表示从下限起。只影响表现，默认不处理。
func set_number_initial(_value: int) -> void:
	pass


## 下一次数量输入的标题（如货名）与“现有”说明；null 表示不写。只影响表现，默认不处理。
func set_number_heading(_title: TextRef, _status: TextRef, _result_line: Callable) -> void:
	pass


## A3 船-05：下一次数量输入卡上方的两栏行（每项 [TextRef 标签, TextRef 数值]）。只影响表现，默认不处理。
func set_number_rows(_rows: Array[Array]) -> void:
	pass


## RC-074：下一次数量输入上限为 0 时说明原因（如“船舱已满”）；null 用通用说明。只影响表现，默认不处理。
func set_number_limit_note(_note: TextRef) -> void:
	pass


## RC-155/156：确认或数量输入附带的只读面板，立即画出、留到紧接着的确认或数量输入作答
## （原版 2A8EB 招募分配的船只水手面板、30130 船型面板）。
## 只影响表现，默认不处理。
func set_prompt_panel(_panel: InfoPanelSpec) -> void:
	pass


## 第二参数为Unicode字符格数；拒绝C0/C1控制字符，空提交3/取消2不写回。
## initial：输入框预填的当前名字（DEC-NAME-INPUT，用户10-24确认的引导规格）；null 为空框。
@abstract func input_name(prompt: TextRef, max_cells: int, initial: TextRef = null) -> Choice

@abstract func show_text(ref: TextRef) -> Choice

## CONTRACT 18：剧情 C8 追加一段文字到当前页，不等待确认、不返回回答；可为协程（打字动画）。
@abstract func append_text(ref: TextRef) -> void

## CONTRACT 18：剧情 C7 显示“继续”标记并等待确认；page 为自上次边界以来追加的文字（可为空）。
@abstract func wait_continue(page: Array[TextRef]) -> Choice

@abstract func pick_on_map(spec: MapPickSpec) -> Choice

@abstract func city_input() -> CityCommand

@abstract func sea_input() -> SeaCommand

@abstract func battle_input(spec: BattleInputSpec) -> BattleCommand

@abstract func duel_input(spec: DuelInputSpec) -> DuelCommand


## 契约 29（ART-12）：在 slot 位置画说话人立绘，留到同一位置再收到 NONE（原版关窗）为止；
## 回到城市、航行、海战、单挑输入或地图选点时表现层一并收起。只影响表现；不实现的交互忽略即可。
func show_portrait(_kind: DialogPortrait.Kind, _id: int, _slot: DialogPortrait.Slot) -> void:
	pass


## A3 ⑥ 王宫拦截：原版淡出、延时、淡入（59AF）。kind 标明是哪段演出，delay 是原版延时计数。
## 只影响表现：不记等待单位、不抽随机。不实现的交互（无头、测试）立即返回。
func blackout(_kind: StringName, _delay: int) -> void:
	pass
