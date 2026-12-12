# A3 ⑧ 造新船选材一屏（定稿帧 11，分镜 船-04）：左边船图卡，右边各材料卡（造价、耐久），下面一行“比第一种”。
# 选项与原版材质菜单相同（value 为材质号 0..5，本港工业值不够的不列）；界面只多看到每种材料的报价与耐久，
# 与 ShipyardNewFlow.material_quotes、下单时同一套算式。作答照旧：选中材质号，取消回单件画面。
# 经典皮肤退回普通文字菜单。
class_name MaterialPickSpec
extends MenuSpec

const MENU: StringName = &"shipyard.material"

## 船型：界面取船图 original:ship_type:<id>:card。
var ship_type: int = -1
var ship_name: TextRef
var cargo: int = 0
var crew_min: int = 0
var crew_max: int = 0
var cannons: int = 0
## 与 options 同序：各材料的报价（金币）与造好后的耐久。
var prices: Array[int] = []
var durabilities: Array[int] = []


static func make_materials(entries: Array[MenuOption], heading: TextRef) -> MaterialPickSpec:
	var spec: MaterialPickSpec = MaterialPickSpec.new()
	spec.id = MENU
	spec.options = entries
	spec.title = heading
	return spec
