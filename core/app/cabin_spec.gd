# A3 ⑧ 改造舱室一屏（定稿帧 12，分镜 船-07）：船员舱、炮舱两条滑条，即时算载货量、要拆的炮和改造费。
# 规则层照原版顺序问：（收费时）报价确认 274 → 船员舱数量 → 炮舱数量 →（拆炮说明）→ 确认 260。
# 界面拿到这份说明后可以把这几问并成一屏：玩家按“确定”时按原顺序依次作答，按“取消”等于第一问取消；
# 只影响表现，经典皮肤或没有接管的界面照旧逐个问。
class_name CabinSpec
extends MenuSpec

const MENU: StringName = &"shipyard.cabins"

var ship_type: int = -1
var ship_name: TextRef
var type_name: TextRef
var crew_min: int = 0
var crew_max: int = 0
var gun_slots: int = 0
## 预填的当前值（DEC-REMODEL-PREFILL）。
var crew: int = 0
var guns: int = 0
## 是否收改造费（新船下单时不收，界面不写费用行）。
var charge: bool = true
## (船员舱, 炮舱) → ShipyardCapacityFlow.preview 的结果：载货量、超载、拆炮数、改造费、付后现金。只读。
var preview: Callable


static func make_cabins(heading: TextRef) -> CabinSpec:
	var spec: CabinSpec = CabinSpec.new()
	spec.id = MENU
	spec.title = heading
	return spec
