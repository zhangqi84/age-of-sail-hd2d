# A3 设施还原新增的整屏视图（②b 信息卡、③ 名单与详情卡……）：挂在 GameUi 的元数据上，用 A3Screens.of(ui)
# 取，game_ui.gd 一行不占（该文件有 1000 行上限）；各批的填卡函数也在 _init 里登记。
class_name A3Screens
extends RefCounted

const META: StringName = &"a3_screens"

var ledger: HdLedgerView = HdLedgerView.new()
var choice: HdChoiceView = HdChoiceView.new()
var duty: HdDutyView = HdDutyView.new()
var info_card: InfoCardView = InfoCardView.new()
var pick_list: HdPickList = HdPickList.new()
var material_picker: MaterialPickerView = MaterialPickerView.new()
var cabins: CabinView = CabinView.new()
## A3 ⑥ 王-03：晋见国王时推近王座（只看菜单、不接管）。
var palace_audience: PalaceAudience = PalaceAudience.new()
## A3 ⑩ 人事一屏（定稿帧 16）：船长变更、人事变更。
var roster: RosterBoard = RosterBoard.new()
## A3 ⑨ 码-04 补给表一屏（定稿帧 15）。
var supply_table: SupplyTableView = SupplyTableView.new()
var fleet_supply: FleetSupplyView = FleetSupplyView.new()
## A3 ⑩ 舰队人事四帧（用户 11-20 批准）：水手编组（定稿帧 18）、酬金设定（定稿帧 20）、队形变更（定稿帧 17）。
var fleet_crew: FleetCrewBoard = FleetCrewBoard.new()
var fleet_wage: FleetWageBoard = FleetWageBoard.new()
var fleet_formation: FleetFormationBoard = FleetFormationBoard.new()
## A3 ⑩ 积载分配（定稿帧 19）：CargoBoardSpec 也是 PickListSpec，要排在 pick_list 前面接过来。
var fleet_cargo: FleetCargoBoard = FleetCargoBoard.new()


## 各批的名单详情卡在这里登记（③ 只定框架，卡内容各设施自填）。
func _init() -> void:
	PersonPickCard.install()
	CommissionPickCard.install()
	HdPickList.register(ShipPickCard.DETAIL, ShipPickCard.fill)
	HdPickList.register(FigureheadCard.DETAIL, FigureheadCard.fill)


## 这个界面宿主的 A3 屏（第一次取时建好）。
static func of(ui: GameUi) -> A3Screens:
	if not ui.has_meta(META):
		ui.set_meta(META, A3Screens.new())
	var screens: A3Screens = ui.get_meta(META)
	return screens


## 会整屏盖住设施对白框的 A3 菜单（选材、改造舱室、补给表）。
static func covers(menu: MenuSpec) -> bool:
	return (
		(
			menu is MaterialPickSpec
			or menu is CabinSpec
			or menu is SupplyTableSpec
			or menu is FleetSupplySpec
			or menu is LedgerSpec
			or menu.id in HdLedgerView.DISCOVERY_ACTIONS
			or menu.context.has("ledger")
		)
		and HdMenuLayout.art != null
	)


func all() -> Array[UiScreen]:
	return [
		ledger,
		info_card,
		fleet_cargo,
		pick_list,
		material_picker,
		cabins,
		palace_audience,
		roster,
		supply_table,
		fleet_supply,
		fleet_crew,
		fleet_wage,
		fleet_formation,
		duty,
		choice,
	]


## 舰队人事一屏正在等数量（刚选了船或人、还留在画面上）时，把 input_number 改成它就地作答的规格；否则为空。
func number_spec(prompt: TextRef, minimum: int, maximum: int) -> FleetNumberSpec:
	if not (fleet_crew.wants_number() or fleet_wage.wants_number()):
		return null
	var start: int = HdNumberInput.take_initial(minimum, maximum)
	return FleetNumberSpec.make_number(prompt, minimum, maximum, start)


## 读档可能更换会话状态，名单每次按当前会话解析，不持有旧状态。
func bind_people(coordinator: GameUiCoordinator) -> void:
	choice.person_for = func(id: int) -> Person:
		var session: GameSession = coordinator.session
		if session == null or session.ctx == null or session.ctx.state == null:
			return null
		return session.ctx.state.person(id)
